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
    r#"
    ALTER TABLE vehicles ADD COLUMN profile_kind TEXT NOT NULL DEFAULT 'maya';
    ALTER TABLE vehicles ADD COLUMN supported INTEGER NOT NULL DEFAULT 1;
    CREATE TABLE IF NOT EXISTS app_kv (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
    );
    CREATE TABLE IF NOT EXISTS knowledge_packs (
        pack_id TEXT PRIMARY KEY,
        kind TEXT NOT NULL,
        version TEXT NOT NULL,
        title TEXT NOT NULL,
        provenance_json TEXT NOT NULL,
        content_sha256 TEXT NOT NULL,
        imported_at TEXT NOT NULL,
        status TEXT NOT NULL
    );
    CREATE TABLE IF NOT EXISTS knowledge_definitions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        pack_id TEXT NOT NULL,
        identifier TEXT NOT NULL,
        name TEXT NOT NULL,
        kind TEXT NOT NULL,
        description TEXT NOT NULL,
        FOREIGN KEY (pack_id) REFERENCES knowledge_packs(pack_id)
    );
    CREATE VIRTUAL TABLE IF NOT EXISTS knowledge_fts USING fts5(
        pack_id, identifier, name, description
    );
    "#,
    r#"
    ALTER TABLE connection_sessions ADD COLUMN interpretation_pack_id TEXT;
    ALTER TABLE connection_sessions ADD COLUMN interpretation_pack_version TEXT;
    ALTER TABLE connection_sessions ADD COLUMN interpretation_pack_sha256 TEXT;
    "#,
];

const SESSION_SELECT: &str = "SELECT id, vehicle_id, adapter_identity, firmware_identity, device_path, bitrate,
                    started_at, ended_at, raw_log_path, raw_log_sha256, source_kind, frame_count, notes
             FROM connection_sessions";
const VEHICLE_SELECT: &str = "SELECT id, nickname, vin, make, model, generation, model_year, trim, engine, transmission, platform, profile_kind, supported
             FROM vehicles";

#[derive(Debug, Error)]
pub enum StorageError {
    #[error(transparent)]
    Sqlite(#[from] rusqlite::Error),
    #[error("refusing to persist a transmitting session")]
    TransmitForbidden,
    #[error("pack content_sha256 is required before the pack can become authoritative")]
    PackIntegrityRequired,
    #[error("injected import failure: {0}")]
    Injected(&'static str),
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
        if exists.is_none() {
            self.conn.execute(
                "INSERT INTO vehicles
             (id, nickname, vin, make, model, generation, model_year, trim, engine, transmission, platform, created_at)
             VALUES ('maya', 'Maya', NULL, 'Skoda', 'Octavia', 'III / 5E', 2018, 'L&K', '1.8 TSI',
                     '7-speed DSG / DQ200 family', 'MQB', datetime('now'))",
                [],
            )?;
        }
        if self.get_kv("selected_vehicle_id")?.is_none() {
            self.set_kv("selected_vehicle_id", "maya")?;
        }
        Ok(())
    }

    pub fn insert_action_plan(
        &self,
        id: &str,
        vehicle_id: &str,
        intent: &str,
        risk_class: &str,
        payload_json: &str,
        _executable: bool,
    ) -> Result<(), StorageError> {
        self.conn.execute(
            "INSERT INTO action_plans (id, vehicle_id, intent, risk_class, payload_json, executable, created_at)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6, datetime('now'))",
            rusqlite::params![id, vehicle_id, intent, risk_class, payload_json, 0_i64],
        )?;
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
        self.query_sessions(&format!("{SESSION_SELECT} ORDER BY started_at DESC"), [])
    }

    pub fn get_session(&self, id: &str) -> Result<Option<CaptureSession>, StorageError> {
        Ok(self
            .conn
            .query_row(
                &format!("{SESSION_SELECT} WHERE id = ?1"),
                [id],
                session_from_row,
            )
            .optional()?)
    }

    /// Delete one capture session row (owner-initiated data deletion). Returns the
    /// deleted row so the caller can also remove its raw log file.
    pub fn delete_session(&self, id: &str) -> Result<Option<CaptureSession>, StorageError> {
        let existing = self.get_session(id)?;
        if existing.is_some() {
            self.conn
                .execute("DELETE FROM connection_sessions WHERE id = ?1", [id])?;
        }
        Ok(existing)
    }

    pub fn executable_plan_count(&self) -> Result<i64, StorageError> {
        let n: i64 = self.conn.query_row(
            "SELECT COUNT(*) FROM action_plans WHERE executable = 1",
            [],
            |row| row.get(0),
        )?;
        Ok(n)
    }

    pub fn upsert_vehicle(&self, v: &VehicleRecord) -> Result<(), StorageError> {
        self.conn.execute(
            "INSERT INTO vehicles (id, nickname, vin, make, model, generation, model_year, trim, engine, transmission, platform, created_at, profile_kind, supported)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, datetime('now'), ?12, ?13)
             ON CONFLICT(id) DO UPDATE SET
               nickname=excluded.nickname, make=excluded.make, model=excluded.model,
               profile_kind=excluded.profile_kind, supported=excluded.supported",
            rusqlite::params![
                v.id,
                v.nickname,
                v.vin,
                v.make,
                v.model,
                v.generation,
                v.model_year,
                v.trim,
                v.engine,
                v.transmission,
                v.platform,
                v.profile_kind,
                v.supported as i64,
            ],
        )?;
        Ok(())
    }

    pub fn list_vehicles(&self) -> Result<Vec<VehicleRecord>, StorageError> {
        let mut stmt = self
            .conn
            .prepare(&format!("{VEHICLE_SELECT} ORDER BY nickname"))?;
        let rows = stmt.query_map([], vehicle_from_row)?;
        Ok(rows.flatten().collect())
    }

    pub fn get_vehicle(&self, id: &str) -> Result<Option<VehicleRecord>, StorageError> {
        Ok(self
            .conn
            .query_row(
                &format!("{VEHICLE_SELECT} WHERE id = ?1"),
                [id],
                vehicle_from_row,
            )
            .optional()?)
    }

    pub fn set_kv(&self, key: &str, value: &str) -> Result<(), StorageError> {
        self.conn.execute(
            "INSERT INTO app_kv (key, value) VALUES (?1, ?2)
             ON CONFLICT(key) DO UPDATE SET value=excluded.value",
            rusqlite::params![key, value],
        )?;
        Ok(())
    }

    pub fn get_kv(&self, key: &str) -> Result<Option<String>, StorageError> {
        Ok(self
            .conn
            .query_row("SELECT value FROM app_kv WHERE key = ?1", [key], |row| {
                row.get(0)
            })
            .optional()?)
    }

    pub fn selected_vehicle_id(&self) -> Result<String, StorageError> {
        Ok(self
            .get_kv("selected_vehicle_id")?
            .unwrap_or_else(|| "maya".into()))
    }

    pub fn select_vehicle(&self, id: &str) -> Result<(), StorageError> {
        if self.get_vehicle(id)?.is_none() {
            return Err(StorageError::Sqlite(rusqlite::Error::QueryReturnedNoRows));
        }
        self.set_kv("selected_vehicle_id", id)
    }

    /// Cheap liveness check used by `core.health`.
    pub fn ping(&self) -> Result<(), StorageError> {
        self.conn.query_row("SELECT 1", [], |_| Ok(()))?;
        Ok(())
    }

    pub fn list_sessions_for(&self, vehicle_id: &str) -> Result<Vec<CaptureSession>, StorageError> {
        self.query_sessions(
            &format!("{SESSION_SELECT} WHERE vehicle_id = ?1 ORDER BY started_at DESC"),
            [vehicle_id],
        )
    }

    fn query_sessions(
        &self,
        sql: &str,
        params: impl rusqlite::Params,
    ) -> Result<Vec<CaptureSession>, StorageError> {
        let mut stmt = self.conn.prepare(sql)?;
        let rows = stmt.query_map(params, session_from_row)?;
        Ok(rows.flatten().collect())
    }

    /// Persist pack metadata + definitions in one transaction.
    /// SHA-256 must already have been verified by the caller (`content_sha256` non-empty).
    pub fn import_pack_atomic(
        &self,
        rec: &PackImport,
        defs: &[(String, String, String, String)],
    ) -> Result<(), StorageError> {
        self.import_pack_atomic_ex(rec, defs, None)
    }

    fn import_pack_atomic_ex(
        &self,
        rec: &PackImport,
        defs: &[(String, String, String, String)],
        fail_after: Option<&'static str>,
    ) -> Result<(), StorageError> {
        if rec.content_sha256.trim().is_empty() {
            return Err(StorageError::PackIntegrityRequired);
        }
        let tx = self.conn.unchecked_transaction()?;
        tx.execute(
            "INSERT INTO knowledge_packs (pack_id, kind, version, title, provenance_json, content_sha256, imported_at, status)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6, datetime('now'), 'ok')
             ON CONFLICT(pack_id) DO UPDATE SET
               version=excluded.version, title=excluded.title, content_sha256=excluded.content_sha256,
               status=excluded.status, imported_at=excluded.imported_at, provenance_json=excluded.provenance_json",
            rusqlite::params![
                rec.pack_id,
                rec.kind,
                rec.version,
                rec.title,
                rec.provenance_json,
                rec.content_sha256,
            ],
        )?;
        if fail_after == Some("after_meta") {
            return Err(StorageError::Injected("after_meta"));
        }
        tx.execute(
            "DELETE FROM knowledge_definitions WHERE pack_id = ?1",
            [&rec.pack_id],
        )?;
        tx.execute(
            "DELETE FROM knowledge_fts WHERE pack_id = ?1",
            [&rec.pack_id],
        )?;
        if fail_after == Some("after_delete") {
            return Err(StorageError::Injected("after_delete"));
        }
        for (i, (identifier, name, kind, description)) in defs.iter().enumerate() {
            tx.execute(
                "INSERT INTO knowledge_definitions (pack_id, identifier, name, kind, description)
                 VALUES (?1, ?2, ?3, ?4, ?5)",
                rusqlite::params![rec.pack_id, identifier, name, kind, description],
            )?;
            tx.execute(
                "INSERT INTO knowledge_fts (pack_id, identifier, name, description) VALUES (?1, ?2, ?3, ?4)",
                rusqlite::params![rec.pack_id, identifier, name, description],
            )?;
            if fail_after == Some("after_first_def") && i == 0 {
                return Err(StorageError::Injected("after_first_def"));
            }
        }
        tx.commit()?;
        Ok(())
    }

    #[cfg(test)]
    pub fn import_pack_fail_after(
        &self,
        rec: &PackImport,
        defs: &[(String, String, String, String)],
        after: &'static str,
    ) -> Result<(), StorageError> {
        self.import_pack_atomic_ex(rec, defs, Some(after))
    }

    pub fn pack_definition_ids(&self, pack_id: &str) -> Result<Vec<String>, StorageError> {
        let mut stmt = self.conn.prepare(
            "SELECT identifier FROM knowledge_definitions WHERE pack_id = ?1 ORDER BY identifier",
        )?;
        let rows = stmt.query_map([pack_id], |row| row.get(0))?;
        Ok(rows.flatten().collect())
    }

    pub fn pack_sha(&self, pack_id: &str) -> Result<Option<String>, StorageError> {
        Ok(self
            .conn
            .query_row(
                "SELECT content_sha256 FROM knowledge_packs WHERE pack_id = ?1",
                [pack_id],
                |row| row.get(0),
            )
            .optional()?)
    }

    pub fn list_packs(&self) -> Result<Vec<(String, String, String, String)>, StorageError> {
        let mut stmt = self.conn.prepare(
            "SELECT pack_id, kind, version, status FROM knowledge_packs ORDER BY pack_id",
        )?;
        let rows = stmt.query_map([], |row| {
            Ok((row.get(0)?, row.get(1)?, row.get(2)?, row.get(3)?))
        })?;
        Ok(rows.flatten().collect())
    }

    pub fn search_definitions(
        &self,
        query: &str,
    ) -> Result<Vec<(String, String, String)>, StorageError> {
        let mut stmt = self.conn.prepare(
            "SELECT pack_id, identifier, name FROM knowledge_fts WHERE knowledge_fts MATCH ?1 LIMIT 50",
        )?;
        let rows = stmt.query_map([query], |row| Ok((row.get(0)?, row.get(1)?, row.get(2)?)))?;
        Ok(rows.flatten().collect())
    }
}

fn session_from_row(row: &rusqlite::Row<'_>) -> rusqlite::Result<CaptureSession> {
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
}

fn vehicle_from_row(row: &rusqlite::Row<'_>) -> rusqlite::Result<VehicleRecord> {
    Ok(VehicleRecord {
        id: row.get(0)?,
        nickname: row.get(1)?,
        vin: row.get(2)?,
        make: row.get(3)?,
        model: row.get(4)?,
        generation: row.get(5)?,
        model_year: row.get(6)?,
        trim: row.get(7)?,
        engine: row.get(8)?,
        transmission: row.get(9)?,
        platform: row.get(10)?,
        profile_kind: row
            .get::<_, Option<String>>(11)?
            .unwrap_or_else(|| "maya".into()),
        supported: row.get::<_, i64>(12).unwrap_or(1) != 0,
    })
}

#[derive(Debug, Clone)]
pub struct PackImport {
    pub pack_id: String,
    pub kind: String,
    pub version: String,
    pub title: String,
    pub provenance_json: String,
    pub content_sha256: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct VehicleRecord {
    pub id: String,
    pub nickname: String,
    pub vin: Option<String>,
    pub make: Option<String>,
    pub model: Option<String>,
    pub generation: Option<String>,
    pub model_year: Option<i64>,
    pub trim: Option<String>,
    pub engine: Option<String>,
    pub transmission: Option<String>,
    pub platform: Option<String>,
    pub profile_kind: String,
    pub supported: bool,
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

    #[test]
    fn vehicle_sessions_are_isolated() {
        let store = Store::open(":memory:").unwrap();
        store.seed_maya_if_needed().unwrap();
        store
            .upsert_vehicle(&VehicleRecord {
                id: "other".into(),
                nickname: "Other".into(),
                vin: None,
                make: Some("Toyota".into()),
                model: Some("Corolla".into()),
                generation: None,
                model_year: Some(2015),
                trim: None,
                engine: None,
                transmission: None,
                platform: Some("generic-obd".into()),
                profile_kind: "generic_obd".into(),
                supported: true,
            })
            .unwrap();
        let mut s = CaptureSession {
            id: "maya-s".into(),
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
            transmitting: false,
            frame_count: 1,
            notes: None,
        };
        store.insert_session(&s).unwrap();
        s.id = "other-s".into();
        s.vehicle_id = "other".into();
        store.insert_session(&s).unwrap();
        assert_eq!(store.list_sessions_for("maya").unwrap().len(), 1);
        assert_eq!(store.list_sessions_for("other").unwrap().len(), 1);
        assert_eq!(store.list_sessions_for("maya").unwrap()[0].id, "maya-s");
        store.select_vehicle("other").unwrap();
        assert_eq!(store.selected_vehicle_id().unwrap(), "other");
    }

    fn rec(sha: &str, title: &str) -> PackImport {
        PackImport {
            pack_id: "generic-obd".into(),
            kind: "generic-obd".into(),
            version: "1.0.0".into(),
            title: title.into(),
            provenance_json: "{}".into(),
            content_sha256: sha.into(),
        }
    }

    #[test]
    fn pack_import_rejects_empty_hash() {
        let store = Store::open(":memory:").unwrap();
        store.seed_maya_if_needed().unwrap();
        let err = store
            .import_pack_atomic(
                &rec("", "x"),
                &[("A".into(), "n".into(), "k".into(), "d".into())],
            )
            .unwrap_err();
        assert!(matches!(err, StorageError::PackIntegrityRequired));
    }

    #[test]
    fn pack_import_rollback_keeps_previous_definitions() {
        let store = Store::open(":memory:").unwrap();
        store.seed_maya_if_needed().unwrap();
        let old = vec![("OLD".into(), "old".into(), "k".into(), "prev".into())];
        store.import_pack_atomic(&rec("aaa", "v1"), &old).unwrap();
        assert_eq!(
            store.pack_definition_ids("generic-obd").unwrap(),
            vec!["OLD"]
        );
        let new = vec![
            ("NEW1".into(), "n1".into(), "k".into(), "d".into()),
            ("NEW2".into(), "n2".into(), "k".into(), "d".into()),
        ];
        let fail = store.import_pack_fail_after(&rec("bbb", "v2"), &new, "after_delete");
        assert!(matches!(fail, Err(StorageError::Injected("after_delete"))));
        assert_eq!(
            store.pack_definition_ids("generic-obd").unwrap(),
            vec!["OLD"]
        );
        assert_eq!(
            store.pack_sha("generic-obd").unwrap().as_deref(),
            Some("aaa")
        );
        store.import_pack_atomic(&rec("bbb", "v2"), &new).unwrap();
        assert_eq!(
            store.pack_definition_ids("generic-obd").unwrap(),
            vec!["NEW1", "NEW2"]
        );
        assert_eq!(
            store.pack_sha("generic-obd").unwrap().as_deref(),
            Some("bbb")
        );
    }

    #[test]
    fn pack_import_rollback_after_partial_defs() {
        let store = Store::open(":memory:").unwrap();
        store.seed_maya_if_needed().unwrap();
        let old = vec![("OLD".into(), "old".into(), "k".into(), "prev".into())];
        store.import_pack_atomic(&rec("aaa", "v1"), &old).unwrap();
        let new = vec![
            ("NEW1".into(), "n1".into(), "k".into(), "d".into()),
            ("NEW2".into(), "n2".into(), "k".into(), "d".into()),
        ];
        let fail = store.import_pack_fail_after(&rec("ccc", "v3"), &new, "after_first_def");
        assert!(matches!(
            fail,
            Err(StorageError::Injected("after_first_def"))
        ));
        assert_eq!(
            store.pack_definition_ids("generic-obd").unwrap(),
            vec!["OLD"]
        );
    }

    fn session(id: &str, vehicle_id: &str, started_at: &str, frame_count: u64) -> CaptureSession {
        CaptureSession {
            id: id.into(),
            vehicle_id: vehicle_id.into(),
            adapter_identity: None,
            firmware_identity: None,
            device_path: None,
            bitrate: Some(500_000),
            started_at: started_at.into(),
            ended_at: None,
            raw_log_path: None,
            raw_log_sha256: None,
            source_kind: "replay".into(),
            listen_only: true,
            transmitting: false,
            frame_count,
            notes: None,
        }
    }

    /// Pre-refactor: load-all-then-filter.
    fn get_session_ref(store: &Store, id: &str) -> Option<CaptureSession> {
        store
            .list_sessions()
            .unwrap()
            .into_iter()
            .find(|s| s.id == id)
    }
    fn list_sessions_for_ref(store: &Store, vehicle_id: &str) -> Vec<CaptureSession> {
        store
            .list_sessions()
            .unwrap()
            .into_iter()
            .filter(|s| s.vehicle_id == vehicle_id)
            .collect()
    }
    fn get_vehicle_ref(store: &Store, id: &str) -> Option<VehicleRecord> {
        store
            .list_vehicles()
            .unwrap()
            .into_iter()
            .find(|v| v.id == id)
    }

    #[test]
    fn keyed_lookups_match_load_all_then_filter() {
        let store = Store::open(":memory:").unwrap();
        store.seed_maya_if_needed().unwrap();
        store
            .upsert_vehicle(&VehicleRecord {
                id: "other".into(),
                nickname: "Other".into(),
                vin: None,
                make: None,
                model: None,
                generation: None,
                model_year: None,
                trim: None,
                engine: None,
                transmission: None,
                platform: None,
                profile_kind: "generic_obd".into(),
                supported: true,
            })
            .unwrap();
        store
            .insert_session(&session("s-early", "maya", "2026-01-01T00:00:00Z", 1))
            .unwrap();
        store
            .insert_session(&session("s-late", "maya", "2026-06-01T00:00:00Z", 2))
            .unwrap();
        store
            .insert_session(&session("s-other", "other", "2026-03-01T00:00:00Z", 3))
            .unwrap();

        assert!(store.get_session("missing").unwrap().is_none());
        assert!(get_session_ref(&store, "missing").is_none());
        assert_eq!(
            store.get_session("s-late").unwrap().map(|s| s.id),
            get_session_ref(&store, "s-late").map(|s| s.id)
        );

        let keyed = store.list_sessions_for("maya").unwrap();
        let reference = list_sessions_for_ref(&store, "maya");
        assert_eq!(
            keyed.iter().map(|s| s.id.as_str()).collect::<Vec<_>>(),
            reference.iter().map(|s| s.id.as_str()).collect::<Vec<_>>()
        );
        assert_eq!(keyed[0].id, "s-late", "ORDER BY started_at DESC");
        for s in &keyed {
            assert!(s.listen_only);
            assert!(!s.transmitting);
        }

        assert!(store.get_vehicle("nope").unwrap().is_none());
        assert_eq!(
            store.get_vehicle("other").unwrap().map(|v| v.id),
            get_vehicle_ref(&store, "other").map(|v| v.id)
        );
    }
}
