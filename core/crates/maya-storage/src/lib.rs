use rusqlite::{Connection, OptionalExtension};
use serde::{Deserialize, Serialize};
use thiserror::Error;

const MIGRATIONS: &[&str] = &[
    r#"
    CREATE TABLE IF NOT EXISTS schema_migrations (
        version INTEGER PRIMARY KEY,
        applied_at TEXT NOT NULL
    );
    "#,
    r#"
    CREATE TABLE IF NOT EXISTS vehicles (
        id TEXT PRIMARY KEY,
        nickname TEXT NOT NULL,
        vin TEXT,
        make TEXT,
        model TEXT,
        generation TEXT,
        model_year INTEGER,
        trim TEXT,
        engine TEXT,
        transmission TEXT,
        platform TEXT,
        created_at TEXT NOT NULL
    );
    "#,
    r#"
    CREATE TABLE IF NOT EXISTS connection_sessions (
        id TEXT PRIMARY KEY,
        vehicle_id TEXT NOT NULL,
        adapter_identity TEXT,
        firmware_identity TEXT,
        device_path TEXT,
        bitrate INTEGER,
        started_at TEXT NOT NULL,
        ended_at TEXT,
        raw_log_path TEXT,
        raw_log_sha256 TEXT,
        FOREIGN KEY (vehicle_id) REFERENCES vehicles(id)
    );
    "#,
    r#"
    CREATE TABLE IF NOT EXISTS ecus (
        id TEXT PRIMARY KEY,
        vehicle_id TEXT NOT NULL,
        logical_address TEXT NOT NULL,
        role TEXT,
        first_seen_at TEXT NOT NULL,
        last_seen_at TEXT NOT NULL,
        FOREIGN KEY (vehicle_id) REFERENCES vehicles(id)
    );
    "#,
    r#"
    CREATE TABLE IF NOT EXISTS action_plans (
        id TEXT PRIMARY KEY,
        vehicle_id TEXT NOT NULL,
        intent TEXT NOT NULL,
        risk_class TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        executable INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
    );
    "#,
    r#"
    ALTER TABLE connection_sessions ADD COLUMN source_kind TEXT;
    ALTER TABLE connection_sessions ADD COLUMN listen_only INTEGER NOT NULL DEFAULT 1;
    ALTER TABLE connection_sessions ADD COLUMN transmitting INTEGER NOT NULL DEFAULT 0;
    ALTER TABLE connection_sessions ADD COLUMN frame_count INTEGER NOT NULL DEFAULT 0;
    ALTER TABLE connection_sessions ADD COLUMN notes TEXT;
    "#,
];

#[derive(Debug, Error)]
pub enum StorageError {
    #[error(transparent)]
    Sqlite(#[from] rusqlite::Error),
    #[error("refusing to persist a transmitting session")]
    TransmitForbidden,
}

pub struct Store {
    conn: Connection,
}

impl Store {
    pub fn open(path: &str) -> Result<Self, StorageError> {
        let conn = if path == ":memory:" {
            Connection::open_in_memory()?
        } else {
            Connection::open(path)?
        };
        conn.busy_timeout(std::time::Duration::from_secs(5))?;
        conn.execute_batch("PRAGMA foreign_keys = ON; PRAGMA journal_mode = WAL;")?;
        let store = Self { conn };
        store.migrate()?;
        Ok(store)
    }

    fn migrate(&self) -> Result<(), StorageError> {
        self.conn.execute(MIGRATIONS[0], [])?;
        let current: i64 = self
            .conn
            .query_row(
                "SELECT COALESCE(MAX(version), 0) FROM schema_migrations",
                [],
                |row| row.get(0),
            )
            .optional()?
            .unwrap_or(0);
        for (idx, sql) in MIGRATIONS.iter().enumerate() {
            let version = (idx + 1) as i64;
            if version <= current {
                continue;
            }
            self.conn.execute_batch(sql)?;
            self.conn.execute(
                "INSERT INTO schema_migrations (version, applied_at) VALUES (?1, datetime('now'))",
                [version],
            )?;
        }
        Ok(())
    }

    pub fn seed_maya_if_needed(&self) -> Result<(), StorageError> {
        let exists: Option<String> = self
            .conn
            .query_row("SELECT id FROM vehicles WHERE id = 'maya'", [], |row| {
                row.get(0)
            })
            .optional()?;
        if exists.is_some() {
            return Ok(());
        }
        self.conn.execute(
            "INSERT INTO vehicles
             (id, nickname, vin, make, model, generation, model_year, trim, engine, transmission, platform, created_at)
             VALUES ('maya', 'Maya', NULL, 'Skoda', 'Octavia', 'III / 5E', 2018, 'L&K', '1.8 TSI',
                     '7-speed DSG / DQ200 family', 'MQB', datetime('now'))",
            [],
        )?;
        Ok(())
    }

    pub fn insert_action_plan(
        &self,
        id: &str,
        vehicle_id: &str,
        intent: &str,
        risk_class: &str,
        payload_json: &str,
        executable: bool,
    ) -> Result<(), StorageError> {
        self.conn.execute(
            "INSERT INTO action_plans (id, vehicle_id, intent, risk_class, payload_json, executable, created_at)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6, datetime('now'))",
            rusqlite::params![id, vehicle_id, intent, risk_class, payload_json, 0_i64],
        )?;
        let _ = executable;
        Ok(())
    }

    pub fn insert_session(&self, session: &CaptureSession) -> Result<(), StorageError> {
        if session.transmitting {
            return Err(StorageError::TransmitForbidden);
        }
        self.conn.execute(
            "INSERT INTO connection_sessions
             (id, vehicle_id, adapter_identity, firmware_identity, device_path, bitrate,
              started_at, ended_at, raw_log_path, raw_log_sha256, source_kind, listen_only,
              transmitting, frame_count, notes)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, 1, 0, ?12, ?13)",
            rusqlite::params![
                session.id,
                session.vehicle_id,
                session.adapter_identity,
                session.firmware_identity,
                session.device_path,
                session.bitrate,
                session.started_at,
                session.ended_at,
                session.raw_log_path,
                session.raw_log_sha256,
                session.source_kind,
                session.frame_count as i64,
                session.notes,
            ],
        )?;
        Ok(())
    }

    pub fn list_sessions(&self) -> Result<Vec<CaptureSession>, StorageError> {
        let mut stmt = self.conn.prepare(
            "SELECT id, vehicle_id, adapter_identity, firmware_identity, device_path, bitrate,
                    started_at, ended_at, raw_log_path, raw_log_sha256, source_kind, frame_count, notes
             FROM connection_sessions ORDER BY started_at DESC",
        )?;
        let rows = stmt.query_map([], |row| {
            Ok(CaptureSession {
                id: row.get(0)?,
                vehicle_id: row.get(1)?,
                adapter_identity: row.get(2)?,
                firmware_identity: row.get(3)?,
                device_path: row.get(4)?,
                bitrate: row.get(5)?,
                started_at: row.get(6)?,
                ended_at: row.get(7)?,
                raw_log_path: row.get(8)?,
                raw_log_sha256: row.get(9)?,
                source_kind: row.get::<_, Option<String>>(10)?.unwrap_or_default(),
                listen_only: true,
                transmitting: false,
                frame_count: row.get::<_, i64>(11)? as u64,
                notes: row.get(12)?,
            })
        })?;
        Ok(rows.flatten().collect())
    }

    pub fn get_session(&self, id: &str) -> Result<Option<CaptureSession>, StorageError> {
        Ok(self.list_sessions()?.into_iter().find(|s| s.id == id))
    }

    pub fn executable_plan_count(&self) -> Result<i64, StorageError> {
        let n: i64 = self.conn.query_row(
            "SELECT COUNT(*) FROM action_plans WHERE executable = 1",
            [],
            |row| row.get(0),
        )?;
        Ok(n)
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CaptureSession {
    pub id: String,
    pub vehicle_id: String,
    pub adapter_identity: Option<String>,
    pub firmware_identity: Option<String>,
    pub device_path: Option<String>,
    pub bitrate: Option<i64>,
    pub started_at: String,
    pub ended_at: Option<String>,
    pub raw_log_path: Option<String>,
    pub raw_log_sha256: Option<String>,
    pub source_kind: String,
    pub listen_only: bool,
    pub transmitting: bool,
    pub frame_count: u64,
    pub notes: Option<String>,
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn migrates_and_seeds() {
        let store = Store::open(":memory:").unwrap();
        store.seed_maya_if_needed().unwrap();
        store.seed_maya_if_needed().unwrap();
        assert_eq!(store.executable_plan_count().unwrap(), 0);
    }

    #[test]
    fn session_insert_rejects_transmit_flag() {
        let store = Store::open(":memory:").unwrap();
        store.seed_maya_if_needed().unwrap();
        let mut session = CaptureSession {
            id: "s1".into(),
            vehicle_id: "maya".into(),
            adapter_identity: None,
            firmware_identity: None,
            device_path: None,
            bitrate: Some(500_000),
            started_at: "2026-09-14T00:00:00Z".into(),
            ended_at: None,
            raw_log_path: None,
            raw_log_sha256: None,
            source_kind: "replay".into(),
            listen_only: true,
            transmitting: true,
            frame_count: 0,
            notes: None,
        };
        assert!(matches!(
            store.insert_session(&session),
            Err(StorageError::TransmitForbidden)
        ));
        session.transmitting = false;
        store.insert_session(&session).unwrap();
        assert_eq!(store.list_sessions().unwrap().len(), 1);
    }
}
