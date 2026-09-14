mod capture;
mod packs;
mod rpc;

use std::env;
use std::io::{self, BufRead, Write};
use std::os::unix::net::UnixListener;
use std::path::PathBuf;
use tracing_subscriber::EnvFilter;

fn default_data_dir() -> PathBuf {
    let home = env::var("HOME").unwrap_or_else(|_| ".".into());
    PathBuf::from(home).join("Library/Application Support/Maya")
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
    let socket = env::args()
        .position(|a| a == "--socket")
        .and_then(|i| env::args().nth(i + 1));
    let data_dir = env::var("MAYA_DATA_DIR")
        .map(PathBuf::from)
        .unwrap_or_else(|_| default_data_dir());
    let db = env::var("MAYA_DB").unwrap_or_else(|_| {
        if memory {
            ":memory:".into()
        } else {
            let path = data_dir.join("maya.sqlite");
            if let Some(parent) = path.parent() {
                let _ = std::fs::create_dir_all(parent);
            }
            path.display().to_string()
        }
    });

    let state = rpc::AppState::new(&db, data_dir, repo_root()).expect("open database");

    if let Some(path) = socket {
        serve_unix(&state, PathBuf::from(path));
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
    let _ = std::fs::remove_file(&path);
    if let Some(parent) = path.parent() {
        let _ = std::fs::create_dir_all(parent);
    }
    let listener = UnixListener::bind(&path).expect("bind unix socket");
    eprintln!("maya-core listening on unix:{}", path.display());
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
