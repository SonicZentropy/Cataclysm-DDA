use axum::{
    extract::{
        ws::{Message, WebSocketUpgrade},
        State,
    },
    response::IntoResponse,
    routing::get,
    Router,
};
use futures_util::{SinkExt, StreamExt};
use std::path::PathBuf;
use tokio::sync::broadcast;
use tower_http::services::ServeDir;

type Frames = broadcast::Sender<String>;

async fn host_ws(ws: WebSocketUpgrade, State(tx): State<Frames>) -> impl IntoResponse {
    ws.on_upgrade(move |mut socket| async move {
        while let Some(Ok(msg)) = socket.recv().await {
            match msg {
                Message::Text(text) => {
                    let _ = tx.send(text.to_string());
                }
                Message::Close(_) => break,
                _ => {}
            }
        }
    })
}

async fn view_ws(ws: WebSocketUpgrade, State(tx): State<Frames>) -> impl IntoResponse {
    ws.on_upgrade(move |socket| async move {
        let mut rx = tx.subscribe();
        let (mut sink, mut stream) = socket.split();
        loop {
            tokio::select! {
                frame = rx.recv() => {
                    match frame {
                        Ok(frame) => {
                            if sink.send(Message::Text(frame.into())).await.is_err() {
                                break;
                            }
                        }
                        Err(broadcast::error::RecvError::Lagged(n)) => {
                            eprintln!("viewer lagged by {n} frames");
                        }
                        Err(broadcast::error::RecvError::Closed) => break,
                    }
                }
                Some(incoming) = stream.next() => {
                    if let Ok(Message::Close(_)) = incoming { break; }
                }
                else => break,
            }
        }
    })
}

#[tokio::main]
async fn main() {
    let root = std::env::args()
        .nth(1)
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("../.."));
    let (tx, _rx) = broadcast::channel::<String>(128);

    let app = Router::new()
        .route("/ws/host", get(host_ws))
        .route("/ws/view", get(view_ws))
        .fallback_service(ServeDir::new(root))
        .with_state(tx);

    let listener = tokio::net::TcpListener::bind("0.0.0.0:8766")
        .await
        .expect("bind 8766");
    println!("spectator relay on http://localhost:8766/spectator/viewer.html");
    axum::serve(listener, app).await.expect("serve");
}
