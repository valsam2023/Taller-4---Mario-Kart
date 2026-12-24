//! Arranque: lee la configuración, conecta a PostgreSQL, migra y levanta HTTP.
//! Aquí (y solo aquí) se "enchufan" las 3 capas entre sí.

use std::sync::Arc;
use std::time::Duration;

use nieve_veloz_backend::business::RaceService;
use nieve_veloz_backend::persistence::PgRaceRepository;
use nieve_veloz_backend::presentation;
use sqlx::postgres::PgPoolOptions;

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    tracing_subscriber::fmt()
        .with_env_filter(
            tracing_subscriber::EnvFilter::try_from_default_env()
                .unwrap_or_else(|_| "info".into()),
        )
        .init();

    // La configuración sale del entorno (nunca escrita en el código).
    let database_url = std::env::var("DATABASE_URL").map_err(|_| "falta DATABASE_URL")?;
    let bind_addr = std::env::var("BIND_ADDR").unwrap_or_else(|_| "0.0.0.0:8080".into());

    // Docker puede arrancar el backend antes de que PostgreSQL esté listo: se reintenta.
    let pool = connect_with_retry(&database_url).await?;
    sqlx::migrate!("./migrations").run(&pool).await?;
    tracing::info!("migraciones aplicadas");

    let service = Arc::new(RaceService::new(PgRaceRepository::new(pool)));
    let app = presentation::router(service);

    let listener = tokio::net::TcpListener::bind(&bind_addr).await?;
    tracing::info!("escuchando en {bind_addr}");
    axum::serve(listener, app)
        .with_graceful_shutdown(async {
            let _ = tokio::signal::ctrl_c().await;
        })
        .await?;
    Ok(())
}

async fn connect_with_retry(url: &str) -> Result<sqlx::PgPool, sqlx::Error> {
    let mut attempt = 0;
    loop {
        attempt += 1;
        match PgPoolOptions::new().max_connections(5).acquire_timeout(Duration::from_secs(5)).connect(url).await {
            Ok(pool) => return Ok(pool),
            Err(e) if attempt < 15 => {
                tracing::warn!("PostgreSQL aún no responde (intento {attempt}): {e}");
                tokio::time::sleep(Duration::from_secs(2)).await;
            }
            Err(e) => return Err(e),
        }
    }
}
