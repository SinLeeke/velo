//! Asynchronous thumbnails for list rows: download once, shrink, keep on disk (velo-services
//! cache), then hand QML a `file:///` URL. Rows are shown immediately with an empty image.

use std::path::PathBuf;
use std::sync::Arc;
use std::sync::atomic::{AtomicU64, Ordering};

use tokio::sync::Semaphore;
use velo_services::CoverArtCache;

use super::rows::file_url;

/// Limits parallel downloads/decodes so a 50-row page does not flood the network or CPU.
const PARALLEL: usize = 4;

/// Invalidates in-flight thumbnail work when a model is replaced.
#[derive(Default)]
pub struct Generation(AtomicU64);

impl Generation {
    /// Starts a new generation (the model was replaced); returns its number.
    pub fn bump(&self) -> u64 {
        self.0.fetch_add(1, Ordering::SeqCst) + 1
    }

    pub fn current(&self) -> u64 {
        self.0.load(Ordering::SeqCst)
    }
}

/// Descarga (o lee de caché) la portada en alta resolución sin generar fondo borroso.
/// Si la URL de Spotify corresponde a una variante chica, prueba primero su versión de 640 px
/// y vuelve a la URL original si esa variante no está disponible.
pub async fn cover_file(covers: &CoverArtCache, url: &str) -> Option<PathBuf> {
    let upgraded = match super::rows::high_res_url(url) {
        Some(better) => covers
            .process_with_blur(&better, false)
            .await
            .ok()
            .map(|assets| assets.cover),
        None => None,
    };
    if upgraded.is_some() {
        return upgraded;
    }
    covers
        .process_with_blur(url, false)
        .await
        .ok()
        .map(|assets| assets.cover)
}

pub struct Thumbnailer {
    covers: Arc<CoverArtCache>,
    permits: Arc<Semaphore>,
    rt: tokio::runtime::Handle,
}

impl Thumbnailer {
    pub fn new(rt: tokio::runtime::Handle, covers: Arc<CoverArtCache>) -> Self {
        Self {
            covers,
            permits: Arc::new(Semaphore::new(PARALLEL)),
            rt,
        }
    }

    /// Para cada `(fila, url remota)`: entrega la portada cacheada en alta resolución y llama a
    /// `done(row, file_url)` salvo que `generation` haya avanzado desde `mine`. QML decodifica al
    /// tamaño real de pantalla mediante `sourceSize`.
    pub fn fill<F>(
        &self,
        generation: Arc<Generation>,
        mine: u64,
        items: Vec<(usize, String)>,
        _px: u32,
        done: F,
    ) where
        F: Fn(usize, String) + Send + Sync + 'static,
    {
        let done = Arc::new(done);
        for (row, url) in items {
            let covers = self.covers.clone();
            let permits = self.permits.clone();
            let generation = generation.clone();
            let done = done.clone();
            self.rt.spawn(async move {
                let Ok(_permit) = permits.acquire_owned().await else {
                    return;
                };
                if generation.current() != mine {
                    return;
                }
                match cover_file(&covers, &url).await {
                    Some(path) if generation.current() == mine => done(row, file_url(&path)),
                    Some(_) => {}
                    None => tracing::debug!("cover download failed"),
                }
            });
        }
    }

    /// Portada individual sin control de generación (avatares, cabeceras).
    pub async fn one(&self, url: &str, _px: u32) -> Option<String> {
        cover_file(&self.covers, url).await.map(|p| file_url(&p))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn generation_invalidates_older_work() {
        let g = Generation::default();
        let a = g.bump();
        assert_eq!(g.current(), a);
        let b = g.bump();
        assert_ne!(g.current(), a);
        assert_eq!(g.current(), b);
    }

    #[tokio::test]
    async fn cover_file_delivers_high_resolution_cover_instead_of_128px_thumb() {
        use wiremock::{Mock, MockServer, ResponseTemplate, matchers::path};

        let server = MockServer::start().await;
        let img = image::DynamicImage::ImageRgb8(image::RgbImage::from_fn(640, 640, |x, y| {
            image::Rgb([(x % 256) as u8, (y % 256) as u8, 120])
        }));
        let mut png = std::io::Cursor::new(Vec::new());
        img.write_to(&mut png, image::ImageFormat::Png).unwrap();
        Mock::given(path("/cover640"))
            .respond_with(ResponseTemplate::new(200).set_body_bytes(png.into_inner()))
            .expect(1)
            .mount(&server)
            .await;

        let dir = tempfile::tempdir().unwrap();
        let cache = CoverArtCache::with_cache_dir(dir.path()).unwrap();
        let path = cover_file(&cache, &format!("{}/cover640", server.uri()))
            .await
            .unwrap();
        let decoded = image::open(&path).unwrap();
        assert_eq!(decoded.width(), 600);
        assert_eq!(decoded.height(), 600);
        server.verify().await;
    }
}
