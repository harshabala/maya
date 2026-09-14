//! Private AF_UNIX socket for optional local IPC. Not used by Maya.app (stdio is primary).

use std::fs::{self, Permissions};
use std::io;
use std::os::unix::fs::PermissionsExt;
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::{Path, PathBuf};

pub fn default_socket_path(data_dir: &Path) -> PathBuf {
    data_dir.join("ipc").join("maya.sock")
}

/// Create `0700` ipc dir, remove a stale socket, bind, then `0600` the socket inode.
pub fn bind_private_socket(path: &Path) -> io::Result<UnixListener> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)?;
        fs::set_permissions(parent, Permissions::from_mode(0o700))?;
    }
    remove_stale_socket(path)?;
    let listener = UnixListener::bind(path)?;
    fs::set_permissions(path, Permissions::from_mode(0o600))?;
    Ok(listener)
}

fn remove_stale_socket(path: &Path) -> io::Result<()> {
    if !path.exists() {
        return Ok(());
    }
    match UnixStream::connect(path) {
        Ok(_) => Err(io::Error::new(
            io::ErrorKind::AddrInUse,
            format!("unix socket in use: {}", path.display()),
        )),
        Err(_) => fs::remove_file(path),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::PermissionsExt;

    #[test]
    fn socket_is_user_only_and_stale_is_removed() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("ipc").join("maya.sock");
        let listener = bind_private_socket(&path).unwrap();
        let parent = path.parent().unwrap();
        assert_eq!(
            fs::metadata(parent).unwrap().permissions().mode() & 0o777,
            0o700
        );
        assert_eq!(
            fs::metadata(&path).unwrap().permissions().mode() & 0o777,
            0o600
        );
        drop(listener);
        // leftover inode looks stale (nothing accepts)
        let listener2 = bind_private_socket(&path).unwrap();
        drop(listener2);
    }

    #[test]
    fn in_use_socket_is_not_stolen() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("ipc").join("maya.sock");
        let live = bind_private_socket(&path).unwrap();
        let err = bind_private_socket(&path).unwrap_err();
        assert_eq!(err.kind(), io::ErrorKind::AddrInUse);
        drop(live);
    }
}
