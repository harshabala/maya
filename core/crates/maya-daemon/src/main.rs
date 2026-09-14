mod capture;
mod packs;
mod rpc;
mod unix_ipc;

use std::env;
use std::io::{self, BufRead, Write};
use std::path::PathBuf;
use tracing_subscriber::EnvFilter;

fn default_data_dir() -> PathBuf {
    let home = env::var("HOME").unwrap_or_else(|_| ".".into());
    PathBuf::from(home).join("Library/Application Support/Maya")
}

fn data_dir_early() -> PathBuf {
    env::var("MAYA_DATA_DIR")
        .map(PathBuf::from)
        .unwrap_or_else(|_| default_data_dir())
}

fn repo_root() -> PathBuf {
    env::var("MAYA_ROOT")
        .map(PathBuf::from)
        .unwrap_or_else(|_| env::current_dir().unwrap_or_else(|_| PathBuf::from(".")))
}

#[tokio::main]
async fn main() {
    tracing_subscriber::fmt()
        .with_env_filter(
            EnvFilter::from_default_env().add_directive("maya_daemon=info".parse().unwrap()),
        )
        .with_writer(io::stderr)
        .init();

    let stdio = env::args().any(|a| a == "--stdio");
    let memory = env::args().any(|a| a == "--memory");
    let socket_flag = env::args().position(|a| a == "--socket");
    let socket = socket_flag.map(|i| {
        env::args()
            .nth(i + 1)
            .filter(|s| !s.starts_with("--"))
            .map(PathBuf::from)
            .unwrap_or_else(|| unix_ipc::default_socket_path(&data_dir_early()))
    });
    let data_dir = data_dir_early();
    let db = env::var("MAYA_DB").unwrap_or_else(|_| {
        if memory {
            ":memory:".into()
        } else {
            let path = data_dir.join("maya.sqlite");
            if let Some(parent) = path.parent() {
                let _ = std::fs::create_dir_all(parent);
                #[cfg(unix)]
                {
                    use std::os::unix::fs::PermissionsExt;
                    let _ =
                        std::fs::set_permissions(parent, std::fs::Permissions::from_mode(0o700));
                }
            }
            path.display().to_string()
        }
    });

    let state = rpc::AppState::new(&db, data_dir, repo_root()).expect("open database");

    if let Some(path) = socket {
        serve_unix(&state, path);
        return;
    }

    if stdio {
        serve_stdio(&state);
        return;
    }

    eprintln!("maya-core {}", maya_rpc::CORE_VERSION);
    eprintln!("use --stdio or --socket <path> for local JSON-RPC (no TCP)");
}

fn serve_stdio(state: &rpc::AppState) {
    let stdin = io::stdin();
    let mut stdout = io::stdout();
    for line in stdin.lock().lines() {
        let line = match line {
            Ok(l) => l,
            Err(_) => break,
        };
        if line.trim().is_empty() {
            continue;
        }
        let response = state.handle_line(&line);
        writeln!(stdout, "{response}").ok();
        stdout.flush().ok();
        if state.shutdown_requested() {
            break;
        }
    }
}

fn serve_unix(state: &rpc::AppState, path: PathBuf) {
    let listener = unix_ipc::bind_private_socket(&path).expect("bind private unix socket");
    eprintln!(
        "maya-core listening on unix:{} (0600, stdio remains primary IPC)",
        path.display()
    );
    for stream in listener.incoming() {
        let mut stream = match stream {
            Ok(s) => s,
            Err(_) => continue,
        };
        let reader = io::BufReader::new(stream.try_clone().expect("clone"));
        for line in reader.lines() {
            let line = match line {
                Ok(l) => l,
                Err(_) => break,
            };
            if line.trim().is_empty() {
                continue;
            }
            let response = state.handle_line(&line);
            writeln!(stream, "{response}").ok();
            stream.flush().ok();
            if state.shutdown_requested() {
                let _ = std::fs::remove_file(&path);
                return;
            }
        }
    }
}
