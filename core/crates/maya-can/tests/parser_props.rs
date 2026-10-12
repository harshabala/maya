//! Property tests: malformed CAN/SLCAN/log input must return errors, never panic.

use maya_can::{
    format_slcan_rx_line, parse_slcan_dump, parse_slcan_line, read_log, CanFrame, LoggedFrame,
    SlcanMessage, MAX_EXTENDED_ID, MAX_STANDARD_ID,
};
use proptest::prelude::*;

proptest! {
    #![proptest_config(ProptestConfig::with_cases(2048))]

    #[test]
    fn any_unicode_line_never_panics(s in "\\PC{0,64}") {
        let _ = parse_slcan_line(&s);
        let _ = parse_slcan_dump(&s);
    }

    #[test]
    fn any_raw_bytes_never_panic(bytes in proptest::collection::vec(any::<u8>(), 0..128)) {
        let text = String::from_utf8_lossy(&bytes);
        let _ = parse_slcan_line(&text);
        let _ = parse_slcan_dump(&text);
    }

    /// Lines shaped like frames (right command letter, hex-ish body, stray multi-byte chars).
    #[test]
    fn frame_shaped_noise_never_panics(
        cmd in prop::sample::select(vec!['t', 'T', 'r', 'R', 'z', 'Z']),
        body in "[0-9A-Fa-fGgäé€+\\- ]{0,40}",
    ) {
        let _ = parse_slcan_line(&format!("{cmd}{body}\r"));
    }

    #[test]
    fn accepted_frames_are_well_formed(
        cmd in prop::sample::select(vec!['t', 'T', 'r', 'R']),
        body in "[0-9A-F]{0,30}",
    ) {
        if let Ok(SlcanMessage::Frame(f)) = parse_slcan_line(&format!("{cmd}{body}")) {
            prop_assert!(f.dlc <= 8);
            prop_assert!(f.remote || f.data.len() == usize::from(f.dlc));
            let max = if f.extended { MAX_EXTENDED_ID } else { MAX_STANDARD_ID };
            prop_assert!(f.arbitration_id <= max);
        }
    }

    #[test]
    fn valid_frames_round_trip(
        extended in any::<bool>(),
        id in 0u32..=MAX_EXTENDED_ID,
        data in proptest::collection::vec(any::<u8>(), 0..=8),
    ) {
        let id = if extended { id } else { id & MAX_STANDARD_ID };
        let frame = CanFrame {
            arbitration_id: id,
            extended,
            remote: false,
            dlc: data.len() as u8,
            data,
        };
        let line = format_slcan_rx_line(&frame);
        prop_assert_eq!(parse_slcan_line(&line), Ok(SlcanMessage::Frame(frame)));
    }

    #[test]
    fn logged_frame_to_frame_never_panics(
        direction in prop::sample::select(vec!["rx", "tx", ""]),
        dlc in any::<u8>(),
        data_hex in "\\PC{0,40}",
        remote in any::<bool>(),
    ) {
        let lf = LoggedFrame {
            timestamp_ns: 0,
            direction: direction.into(),
            channel: "c".into(),
            arbitration_id: 0,
            extended: false,
            dlc,
            data_hex,
            remote,
        };
        let r = lf.to_frame();
        if lf.direction != "rx" {
            prop_assert!(r.is_err());
        }
    }

    #[test]
    fn arbitrary_log_files_never_panic(
        bytes in proptest::collection::vec(any::<u8>(), 0..512),
        zst in any::<bool>(),
    ) {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join(if zst { "x.jsonl.zst" } else { "x.jsonl" });
        std::fs::write(&path, &bytes).unwrap();
        let _ = read_log(&path);
    }
}

#[test]
fn log_with_tx_direction_is_rejected() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("t.jsonl");
    std::fs::write(
        &path,
        "{\"timestamp_ns\":0,\"direction\":\"tx\",\"channel\":\"c\",\"arbitration_id\":1,\"extended\":false,\"dlc\":0,\"data_hex\":\"\"}\n",
    )
    .unwrap();
    assert!(read_log(&path).is_err());
}
