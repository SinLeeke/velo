//! cargo run -p velo-player --example analysis_probe -- [URI1 URI2 URI3]
use std::time::Duration;

use librespot_core::{Session, SessionConfig, authentication::Credentials};
use velo_player::{analysis::AnalysisCache, login, parse_track_uri};

#[tokio::main]
async fn main() -> anyhow::Result<()> {
    let mut uris: Vec<String> = std::env::args().skip(1).collect();
    if uris.is_empty() {
        uris = [
            "spotify:track:4uLU6hMCjMI75M1A2tKUQC",
            "spotify:track:0eGsygTp906u18L0Oimnem",
            "spotify:track:11dFghVXANMlKmJXsNCQvb",
        ]
        .map(String::from)
        .to_vec();
    }
    if uris.len() != 3 || uris.iter().any(|uri| parse_track_uri(uri).is_err()) {
        anyhow::bail!("Se requieren tres URIs canónicas de canción.");
    }

    velo_player::install_crypto_provider();
    let access = login::access_token_from_store(login::keyring_store()).await?;
    let session = Session::new(
        SessionConfig {
            device_id: velo_player::stable_device_id("velo-M3a-analysis-probe"),
            ..Default::default()
        },
        None,
    );
    tokio::time::timeout(
        Duration::from_secs(15),
        session.connect(Credentials::with_access_token(access), false),
    )
    .await?
    .map_err(|_| anyhow::anyhow!("No se pudo abrir la sesión de audio."))?;

    let results = AnalysisCache::default().fetch(&session, &uris).await;
    for uri in uris {
        if let Some(analysis) = results.get(&uri) {
            let key = if analysis.camelot_key.is_empty() {
                "-"
            } else {
                analysis.camelot_key
            };
            println!("{} {} {}", analysis.bpm, key, analysis.beats_ms.len());
        }
    }
    session.shutdown();
    Ok(())
}
