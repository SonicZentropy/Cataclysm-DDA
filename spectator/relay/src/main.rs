use axum::{
    extract::{
        ws::{Message, WebSocketUpgrade},
        Query, State,
    },
    http::{header, HeaderValue, StatusCode},
    response::{IntoResponse, Response},
    routing::get,
    Router,
};
use futures_util::{SinkExt, StreamExt};
use std::collections::HashMap;
use std::path::PathBuf;
use std::sync::{Arc, Mutex};
use std::time::Instant;
use tokio::sync::broadcast;
use tower::ServiceBuilder;
use tower_http::compression::CompressionLayer;
use tower_http::services::ServeDir;
use tower_http::set_header::SetResponseHeaderLayer;

const MAX_FRAME_BYTES: usize = 4 * 1024 * 1024;
const CACHE_CONTROL: &str = "public, max-age=300, must-revalidate";

struct RoomState {
    tx: broadcast::Sender<String>,
    viewers: usize,
    last_frame: Option<Instant>,
}

#[derive(Clone)]
struct AppState {
    rooms: Arc<Mutex<HashMap<String, RoomState>>>,
    /// When set, hosts must pass `?token=` matching this value.
    host_token: Option<String>,
}

fn default_room() -> String {
    "main".to_string()
}

fn room_of( q: &HashMap<String, String> ) -> String {
    q.get( "room" )
        .cloned()
        .filter( |r| !r.is_empty() && r.len() <= 64 && r.chars().all( |c| c.is_ascii_alphanumeric() || c == '-' || c == '_' ) )
        .unwrap_or_else( default_room )
}

fn sender_for( state: &AppState, room: &str ) -> broadcast::Sender<String> {
    let mut map = state.rooms.lock().expect( "rooms lock" );
    map.entry( room.to_string() )
        .or_insert_with( || RoomState {
            tx: broadcast::channel( 128 ).0,
            viewers: 0,
            last_frame: None,
        } )
        .tx
        .clone()
}

async fn rooms_json( State( state ): State<AppState> ) -> impl IntoResponse {
    let map = state.rooms.lock().expect( "rooms lock" );
    let mut list: Vec<String> = map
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
    ( [ ( header::CONTENT_TYPE, "application/json" ) ], format!( "[{}]", list.join( "," ) ) )
}

async fn host_ws(
    ws: WebSocketUpgrade,
    State( state ): State<AppState>,
    Query( q ): Query<HashMap<String, String>>,
) -> Response {
    if let Some( expected ) = &state.host_token {
        if q.get( "token" ).map( String::as_str ) != Some( expected.as_str() ) {
            return ( StatusCode::FORBIDDEN, "invalid host token" ).into_response();
        }
    }
    let room = room_of( &q );
    ws.on_upgrade( move |mut socket| async move {
        let tx = sender_for( &state, &room );
        while let Some( Ok( msg ) ) = socket.recv().await {
            match msg {
                Message::Text( text ) => {
                    if text.len() > MAX_FRAME_BYTES {
                        eprintln!( "dropping {}-byte frame in room {room}", text.len() );
                        continue;
                    }
                    let _ = tx.send( text.to_string() );
                    if let Ok( mut map ) = state.rooms.lock() {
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
    State( state ): State<AppState>,
    Query( q ): Query<HashMap<String, String>>,
) -> impl IntoResponse {
    let room = room_of( &q );
    ws.on_upgrade( move |socket| async move {
        let tx = sender_for( &state, &room );
        if let Ok( mut map ) = state.rooms.lock() {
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
        if let Ok( mut map ) = state.rooms.lock() {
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
    let host_token = std::env::var( "BOYD_HOST_TOKEN" ).ok().filter( |t| !t.is_empty() );

    let state = AppState {
        rooms: Arc::new( Mutex::new( HashMap::new() ) ),
        host_token: host_token.clone(),
    };

    let static_files = ServiceBuilder::new()
        .layer( SetResponseHeaderLayer::if_not_present(
                    header::CACHE_CONTROL, HeaderValue::from_static( CACHE_CONTROL ) ) )
        .service( ServeDir::new( root.clone() )
                  .precompressed_br()
                  .precompressed_gzip() );

    let app = Router::new()
        .route( "/ws/host", get( host_ws ) )
        .route( "/ws/view", get( view_ws ) )
        .route( "/rooms", get( rooms_json ) )
        .fallback_service( static_files )
        .with_state( state )
        // On-the-fly compression is the fallback for assets without a .br/.gz sibling.
        .layer( CompressionLayer::new() );

    let listener = tokio::net::TcpListener::bind( ( "0.0.0.0", port ) )
        .await
        .expect( "bind" );
    println!( "serving {} on http://localhost:{port}/index.html", root.display() );
    println!( "spectator viewer http://localhost:{port}/spectator/viewer.html" );
    if host_token.is_some() {
        println!( "host publishing requires ?token=" );
    }
    axum::serve( listener, app ).await.expect( "serve" );
}
