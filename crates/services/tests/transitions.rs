use velo_services::transitions::{Transition, TransitionStore};

#[test]
fn persists_edits_by_playlist_and_direction() {
    let config = tempfile::tempdir().unwrap();
    let store = TransitionStore::with_config_dir(config.path());
    let manual = Transition::from_input("manual", 3250, 1250, "lineal").unwrap();
    let other = Transition::from_input("manual", 1000, 0, "lineal").unwrap();
    store.set("playlist1", "a", "b", manual).unwrap();
    store.set("playlist1", "b", "a", other).unwrap();
    store.set("playlist2", "a", "b", other).unwrap();

    let reopened = TransitionStore::with_config_dir(config.path());
    assert_eq!(reopened.get("playlist1", "a", "b").unwrap(), manual);
    assert_eq!(reopened.get("playlist1", "b", "a").unwrap(), other);
    assert_eq!(reopened.get("playlist2", "a", "b").unwrap(), other);
    assert!(reopened.clear("playlist1", "a", "b").unwrap());
    assert!(!reopened.clear("playlist1", "a", "b").unwrap());
    assert_eq!(store.get("playlist1", "a", "b").unwrap(), Transition::Auto);
    assert_eq!(store.get("playlist1", "b", "a").unwrap(), other);
}

#[test]
fn ignores_invalid_json_and_accepts_the_next_edit() {
    let config = tempfile::tempdir().unwrap();
    let dir = config.path().join("transitions");
    std::fs::create_dir(&dir).unwrap();
    std::fs::write(dir.join("playlist.json"), b"[broken").unwrap();
    let store = TransitionStore::with_config_dir(config.path());
    assert_eq!(store.get("playlist", "a", "b").unwrap(), Transition::Auto);
    let manual = Transition::from_input("manual", 12000, 30000, "lineal").unwrap();
    store.set("playlist", "a", "b", manual).unwrap();
    assert_eq!(store.get("playlist", "a", "b").unwrap(), manual);
}

#[test]
fn round_trips_graves_with_the_existing_qml_fields() {
    let config = tempfile::tempdir().unwrap();
    let store = TransitionStore::with_config_dir(config.path());
    let manual = Transition::from_input("manual", 2500, 1250, "graves").unwrap();
    store.set("playlist", "a", "b", manual).unwrap();
    let restored = store.get("playlist", "a", "b").unwrap();
    assert_eq!(restored, manual);
    assert_eq!(
        serde_json::from_str::<serde_json::Value>(&restored.to_json()).unwrap(),
        serde_json::json!({"mode": "manual", "preset": "custom", "durationMs": 2500,
            "startBMs": 1250, "volume": "smooth_crossfade", "eq": "bass_swap_center",
            "filter": "none", "effect": "none", "loop": 0, "beatSync": false, "curve": "graves"})
    );
}

#[test]
fn validates_manual_limits_and_auto_ignores_manual_fields() {
    for (duration, start) in [(999, 0), (12001, 0), (1000, -1), (1000, 30001)] {
        assert!(Transition::from_input("manual", duration, start, "lineal").is_err());
    }
    for (duration, start) in [(1000, 0), (12000, 30000)] {
        assert!(Transition::from_input("manual", duration, start, "lineal").is_ok());
    }
    assert!(Transition::from_input("unknown", 1000, 0, "lineal").is_err());
    assert!(Transition::from_input("manual", 1000, 0, "unknown").is_err());
    assert_eq!(
        Transition::from_input("auto", 0, -1, "").unwrap(),
        Transition::Auto
    );
}

#[test]
fn rejects_playlist_ids_that_can_escape_the_store() {
    let config = tempfile::tempdir().unwrap();
    let store = TransitionStore::with_config_dir(config.path());
    for id in ["", "..", "../playlist", "folder\\playlist", "C:playlist"] {
        assert!(store.set(id, "a", "b", Transition::Auto).is_err());
    }
}

#[test]
fn exposes_all_qml_fields_for_auto_and_manual() {
    let parse = |transition: Transition| {
        serde_json::from_str::<serde_json::Value>(&transition.to_json()).unwrap()
    };
    assert_eq!(
        parse(Transition::Auto),
        serde_json::json!({"mode": "auto", "preset": "auto", "durationMs": 6000,
            "startBMs": 0, "volume": "smooth_crossfade", "eq": "none", "filter": "none",
            "effect": "none", "loop": 0, "beatSync": false, "curve": "lineal"})
    );
    let manual = Transition::from_input("manual", 3250, 1250, "lineal").unwrap();
    assert_eq!(
        parse(manual),
        serde_json::json!({"mode": "manual", "preset": "custom", "durationMs": 3250,
            "startBMs": 1250, "volume": "smooth_crossfade", "eq": "none", "filter": "none",
            "effect": "none", "loop": 0, "beatSync": false, "curve": "lineal"})
    );
}

#[test]
fn reads_m1_entries_and_round_trips_a_full_pair_edit() {
    let config = tempfile::tempdir().unwrap();
    let dir = config.path().join("transitions");
    std::fs::create_dir(&dir).unwrap();
    std::fs::write(dir.join("playlist.json"), r#"[
        {"uri_a":"a","uri_b":"b","mode":"manual","durationMs":2500,"startBMs":1250,"curve":"graves"},
        {"uri_a":"b","uri_b":"c","mode":"manual","filter":"invalid"}
    ]"#).unwrap();
    let store = TransitionStore::with_config_dir(config.path());
    let old = store.get("playlist", "a", "b").unwrap().recipe();
    assert_eq!(old.eq.id(), "bass_swap_center");
    assert_eq!(old.start_b_ms, 1250);
    let transition = Transition::from_json(
        r#"{
        "mode":"manual","preset":"crescendo","durationMs":4500,"startBMs":1000,
        "volume":"overlap","eq":"bass_swap_end","filter":"highpass_out",
        "effect":"echo_half_end_out","loop":8,"beatSync":true,"curve":"graves"
    }"#,
    )
    .unwrap();
    assert!(store.set("playlist", "b", "c", transition).unwrap());
    assert!(!store.set("playlist", "b", "c", transition).unwrap());
    let reopened = TransitionStore::with_config_dir(config.path());
    let restored = reopened.get("playlist", "b", "c").unwrap();
    assert_eq!(restored, transition);
    assert_eq!(reopened.get("playlist", "a", "b").unwrap().recipe(), old);
    let json: serde_json::Value = serde_json::from_str(&restored.to_json()).unwrap();
    assert_eq!(
        json,
        serde_json::json!({"mode":"manual","preset":"crescendo",
        "durationMs":4500,"startBMs":1000,"volume":"overlap","eq":"bass_swap_end",
        "filter":"highpass_out","effect":"echo_half_end_out","loop":8,"beatSync":true,
        "curve":"lineal"})
    );
}

#[test]
fn fills_preset_defaults_and_rejects_invalid_fields() {
    let legacy = Transition::from_json(r#"{"curve":"graves"}"#)
        .unwrap()
        .recipe();
    assert_eq!(legacy.eq.id(), "bass_swap_center");
    assert!(Transition::from_json("{}").is_err());
    let fusion = Transition::from_json(r#"{"mode":"manual","preset":"fusion"}"#)
        .unwrap()
        .recipe();
    assert_eq!(fusion.eq.id(), "bass_swap_center");
    assert_eq!(fusion.filter.id(), "lowpass_in_highpass_out");
    assert!(fusion.beat_sync);
    for (field, bad) in [
        ("mode", serde_json::json!("preset")),
        ("preset", serde_json::json!("random")),
        ("volume", serde_json::json!("none")),
        ("eq", serde_json::json!("graves")),
        ("filter", serde_json::json!("custom")),
        ("effect", serde_json::json!("delay")),
        ("curve", serde_json::json!("unknown")),
        ("durationMs", serde_json::json!(999)),
        ("startBMs", serde_json::json!(30001)),
        ("loop", serde_json::json!(3)),
        ("beatSync", serde_json::json!(1)),
    ] {
        let mut json = serde_json::json!({"mode":"manual"});
        json[field] = bad;
        assert!(Transition::from_json(&json.to_string()).is_err(), "{field}");
    }
}
