use axum::{
    extract::{
        ws::{Message, WebSocketUpgrade},
        Query, State,
    },
    response::IntoResponse,
    routing::get,
    Router,
};
use futures_util::{SinkExt, StreamExt};
use std::collections::HashMap;
use std::path::PathBuf;
use std::sync::{Arc, Mutex};
use std::time::Instant;
use tokio::sync::broadcast;
use tower_http::compression::CompressionLayer;
use tower_http::services::ServeDir;

struct RoomState {
    tx: broadcast::Sender<String>,
    viewers: usize,
    last_frame: Option<Instant>,
}

type Rooms = Arc<Mutex<HashMap<String, RoomState>>>;

fn default_room() -> String {
    "main".to_string()
}

fn room_of( q: &HashMap<String, String> ) -> String {
    q.get( "room" ).cloned().filter( |r| !r.is_empty() ).unwrap_or_else( default_room )
}

fn sender_for( rooms: &Rooms, room: &str ) -> broadcast::Sender<String> {
    let mut map = rooms.lock().expect( "rooms lock" );
    map.entry( room.to_string() )
        .or_insert_with( || RoomState {
            tx: broadcast::channel( 128 ).0,
            viewers: 0,
            last_frame: None,
        } )
        .tx
        .clone()
}

async fn rooms_json( State( rooms ): State<Rooms> ) -> impl IntoResponse {
    let map = rooms.lock().expect( "rooms lock" );
    let mut list: Vec<_> = map
        .iter()
        .map( |( name, st )| {
            let age = st
                .last_frame
                .map( |t| t.elapsed().as_secs().to_string() )
                .unwrap_or_else( || "null".to_string() );
            format!(
                "{{\"room\":\"{}\",\"viewers\":{},\"ageSeconds\":{}}}",
                name.replace( '"', "" ),
                st.viewers,
                age
            )
        } )
        .collect();
    list.sort();
    ( [ ( "content-type", "application/json" ) ], format!( "[{}]", list.join( "," ) ) )
}

async fn host_ws(
    ws: WebSocketUpgrade,
    State( rooms ): State<Rooms>,
    Query( q ): Query<HashMap<String, String>>,
) -> impl IntoResponse {
    let room = room_of( &q );
    ws.on_upgrade( move |mut socket| async move {
        let tx = sender_for( &rooms, &room );
        while let Some( Ok( msg ) ) = socket.recv().await {
            match msg {
                Message::Text( text ) => {
                    let _ = tx.send( text.to_string() );
                    if let Ok( mut map ) = rooms.lock() {
                        if let Some( st ) = map.get_mut( &room ) {
                            st.last_frame = Some( Instant::now() );
                        }
                    }
                }
                Message::Close( _ ) => break,
                _ => {}
            }
        }
    } )
}

async fn view_ws(
    ws: WebSocketUpgrade,
    State( rooms ): State<Rooms>,
    Query( q ): Query<HashMap<String, String>>,
) -> impl IntoResponse {
    let room = room_of( &q );
    ws.on_upgrade( move |socket| async move {
        let tx = sender_for( &rooms, &room );
        if let Ok( mut map ) = rooms.lock() {
            if let Some( st ) = map.get_mut( &room ) {
                st.viewers += 1;
            }
        }
        let mut rx = tx.subscribe();
        let ( mut sink, mut stream ) = socket.split();
        loop {
            tokio::select! {
                frame = rx.recv() => {
                    match frame {
                        Ok( frame ) => {
                            if sink.send( Message::Text( frame.into() ) ).await.is_err() {
                                break;
                            }
                        }
                        Err( broadcast::error::RecvError::Lagged( n ) ) => {
                            eprintln!( "viewer lagged by {n} frames in room {room}" );
                        }
                        Err( broadcast::error::RecvError::Closed ) => break,
                    }
                }
                Some( incoming ) = stream.next() => {
                    if let Ok( Message::Close( _ ) ) = incoming { break; }
                }
                else => break,
            }
        }
        if let Ok( mut map ) = rooms.lock() {
            if let Some( st ) = map.get_mut( &room ) {
                st.viewers = st.viewers.saturating_sub( 1 );
            }
        }
    } )
}

#[tokio::main]
async fn main() {
    let root = std::env::args()
        .nth( 1 )
        .map( PathBuf::from )
        .unwrap_or_else( || PathBuf::from( "." ) );
    let port: u16 = std::env::args()
        .nth( 2 )
        .and_then( |p| p.parse().ok() )
        .unwrap_or( 8766 );
    let rooms: Rooms = Arc::new( Mutex::new( HashMap::new() ) );

    let app = Router::new()
        .route( "/ws/host", get( host_ws ) )
        .route( "/ws/view", get( view_ws ) )
        .route( "/rooms", get( rooms_json ) )
        .fallback_service( ServeDir::new( root.clone() ) )
        .with_state( rooms )
        .layer( CompressionLayer::new() );

    let listener = tokio::net::TcpListener::bind( ( "0.0.0.0", port ) )
        .await
        .expect( "bind" );
    println!( "serving {} on http://localhost:{port}/index.html", root.display() );
    println!( "spectator viewer http://localhost:{port}/spectator/viewer.html" );
    axum::serve( listener, app ).await.expect( "serve" );
}
