// BOYD spectator viewer. Consumes frame packets from the relay over WebSocket.
// Stage 1: world tiles. Stage 2: message log events in the same packet.
const canvas = document.getElementById( 'view' );
const ctx = canvas.getContext( '2d' );
const statusEl = document.getElementById( 'status' );
const messagesEl = document.getElementById( 'messages' );

const TILESET = new URLSearchParams( location.search ).get( 'tileset' ) || 'UltimateCataclysm';
const CONFIG_URL = `../gfx/${TILESET}/tile_config.json`;
const IMAGE_BASE = `../gfx/${TILESET}/`;

const sprites = new Map();
const spritesByIndex = new Map();
const images = new Map();
let lastMessages = [];

function spriteIndexToRect( image, index, sw, sh ) {
    const cols = Math.max( 1, Math.floor( image.width / sw ) );
    return { x: ( index % cols ) * sw, y: Math.floor( index / cols ) * sh, w: sw, h: sh };
}

async function loadTileset() {
    const config = await ( await fetch( CONFIG_URL ) ).json();
    const tileSize = config.tile_info && config.tile_info[0] || { width: 32, height: 32 };
    const sw = tileSize.width, sh = tileSize.height;
    for ( const group of config['tiles-new'] || [] ) {
        const url = IMAGE_BASE + group.file;
        if ( !images.has( url ) ) {
            const img = new Image();
            img.src = url;
            await img.decode();
            images.set( url, img );
        }
        const img = images.get( url );
        const gsw = group.sprite_width || sw, gsh = group.sprite_height || sh;
        for ( const entry of group.tiles || [] ) {
            const rec = {
                image: img,
                bg: entry.bg === undefined ? null : spriteIndexToRect( img, entry.bg, gsw, gsh ),
                fg: entry.fg === undefined ? null : spriteIndexToRect( img, entry.fg, gsw, gsh )
            };
            const ids = Array.isArray( entry.id ) ? entry.id : [entry.id];
            for ( const id of ids ) {
                sprites.set( id, rec );
            }
            if ( entry.bg !== undefined ) spritesByIndex.set( entry.bg, rec );
            if ( entry.fg !== undefined ) spritesByIndex.set( entry.fg, rec );
        }
    }
    return { sw, sh };
}

function drawSprite( entry, rect, x, y, sw, sh, light ) {
    if ( !rect ) return;
    ctx.drawImage( entry.image, rect.x, rect.y, rect.w, rect.h, x, y, sw, sh );
    if ( light < 4 ) {
        ctx.fillStyle = `rgba(0,0,0,${( 4 - light ) * 0.18})`;
        ctx.fillRect( x, y, sw, sh );
    }
}

function render( frame ) {
    const sw = frame.tileWidth || 32, sh = frame.tileHeight || 32;
    if ( canvas.width !== frame.w * sw || canvas.height !== frame.h * sh ) {
        canvas.width = frame.w * sw;
        canvas.height = frame.h * sh;
    }
    ctx.fillStyle = '#000';
    ctx.fillRect( 0, 0, canvas.width, canvas.height );
    for ( const cell of frame.tiles || [] ) {
        const isIndex = cell.sid !== undefined;
        const entry = isIndex ? spritesByIndex.get( cell.sid ) : sprites.get( cell.id );
        if ( !entry ) continue;
        const x = cell.x * sw, y = cell.y * sh;
        const light = cell.light === undefined ? 4 : cell.light;
        if ( isIndex ) {
            const rect = cell.fg ? entry.fg : entry.bg;
            drawSprite( entry, rect, x, y, sw, sh, light );
        } else {
            drawSprite( entry, entry.bg, x, y, sw, sh, light );
            drawSprite( entry, entry.fg, x, y, sw, sh, light );
        }
    }
    const msgs = frame.messages || [];
    if ( JSON.stringify( msgs ) !== JSON.stringify( lastMessages ) ) {
        lastMessages = msgs;
        messagesEl.innerHTML = msgs.map( m =>
            `<div>${String( m.text || '' ).replace( /[<>&]/g, c => ( {'<':'&lt;','>':'&gt;','&':'&amp;'} )[c] )}</div>`
        ).join( '' );
        messagesEl.scrollTop = messagesEl.scrollHeight;
    }
    statusEl.textContent = `turn ${frame.turn || 0} · ${( frame.tiles || [] ).length} tiles`;
}

async function main() {
    const { sw, sh } = await loadTileset();
    const scheme = location.protocol === 'https:' ? 'wss' : 'ws';
    const url = `${scheme}://${location.host}/ws/view`;
    ctx.fillStyle = '#000';
    ctx.fillRect( 0, 0, canvas.width, canvas.height );
    ctx.fillStyle = '#888';
    ctx.font = '16px monospace';
    ctx.fillText( 'Waiting for host frames…', 20, 30 );
    const ws = new WebSocket( url );
    ws.onopen = () => { statusEl.textContent = 'connected — waiting for frames'; };
    ws.onmessage = e => {
        try { render( JSON.parse( e.data ) ); }
        catch ( err ) { statusEl.textContent = 'bad frame: ' + err.message; }
    };
    ws.onclose = () => { statusEl.textContent = `disconnected (tiles ${sw}x${sh}); retrying…`; setTimeout( main, 2000 ); };
    ws.onerror = () => ws.close();
}

window.__spectatorRender = render;
main().catch( e => { statusEl.textContent = 'tileset load failed: ' + e.message; } );
