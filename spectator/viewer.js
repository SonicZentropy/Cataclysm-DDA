// BOYD spectator viewer. Consumes frame packets from the relay over WebSocket.
// Stage 1: world tiles. Stage 2: message log events in the same packet.
const canvas = document.getElementById( 'view' );
const ctx = canvas.getContext( '2d' );
const statusEl = document.getElementById( 'status' );
const messagesEl = document.getElementById( 'messages' );

const TILESET = new URLSearchParams( location.search ).get( 'tileset' ) || 'UltimateCataclysm';
const ROOM = new URLSearchParams( location.search ).get( 'room' ) || 'main';
const CONFIG_URL = `../gfx/${TILESET}/tile_config.json`;
const IMAGE_BASE = `../gfx/${TILESET}/`;

const sprites = new Map();
const images = new Map();
let lastMessages = [];

function toSpriteIndex( value ) {
    if ( value === undefined || value === null ) return null;
    if ( Array.isArray( value ) ) {
        if ( !value.length ) return null;
        const first = value[0];
        return typeof first === 'number' ? first : ( first && first.sprite !== undefined ? first.sprite : null );
    }
    return typeof value === 'number' ? value : null;
}

function spriteIndexToRect( image, index, sw, sh ) {
    const cols = Math.max( 1, Math.floor( image.width / sw ) );
    return { x: ( index % cols ) * sw, y: Math.floor( index / cols ) * sh, w: sw, h: sh };
}

async function loadTileset() {
    const config = await ( await fetch( CONFIG_URL ) ).json();
    const tileSize = config.tile_info && config.tile_info[0] || { width: 32, height: 32 };
    const sw = tileSize.width, sh = tileSize.height;

    // fg/bg are global sprite indices across every file of the tileset, and an
    // entry may reference a sprite that lives in a different file than its own.
    const ranges = [];
    let offset = 0;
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
        const cols = Math.max( 1, Math.floor( img.width / gsw ) );
        const count = cols * Math.max( 1, Math.floor( img.height / gsh ) );
        ranges.push( { start: offset, count, image: img, sw: gsw, sh: gsh } );
        offset += count;
    }

    const rectFor = value => {
        const idx = toSpriteIndex( value );
        if ( idx === null ) return null;
        for ( const r of ranges ) {
            if ( idx >= r.start && idx < r.start + r.count ) {
                return { image: r.image, ...spriteIndexToRect( r.image, idx - r.start, r.sw, r.sh ) };
            }
        }
        return null;
    };

    for ( const group of config['tiles-new'] || [] ) {
        for ( const entry of group.tiles || [] ) {
            const makeRec = ( fg, bg ) => ( { fg: rectFor( fg ), bg: rectFor( bg ) } );
            const rec = makeRec( entry.fg, entry.bg );
            const ids = Array.isArray( entry.id ) ? entry.id : [entry.id];
            for ( const id of ids ) {
                sprites.set( id, rec );
                // Connected/multitile variants: "center", "edge", "end_piece", ...
                for ( const add of entry.additional_tiles || [] ) {
                    sprites.set( `${id}_${add.id}`, makeRec( add.fg, add.bg ) );
                }
            }
        }
    }
    return { sw, sh };
}

function drawSprite( rect, x, y, sw, sh, light ) {
    if ( !rect ) return;
    ctx.drawImage( rect.image, rect.x, rect.y, rect.w, rect.h, x, y, sw, sh );
    if ( light < 4 ) {
        ctx.fillStyle = `rgba(0,0,0,${( 4 - light ) * 0.18})`;
        ctx.fillRect( x, y, sw, sh );
    }
}

function render( frame ) {
    window.__spectatorLastFrame = frame;
    window.__spectatorSprites = sprites;
    const sw = frame.tileWidth || 32, sh = frame.tileHeight || 32;
    if ( canvas.width !== frame.w * sw || canvas.height !== frame.h * sh ) {
        canvas.width = frame.w * sw;
        canvas.height = frame.h * sh;
    }
    ctx.fillStyle = '#000';
    ctx.fillRect( 0, 0, canvas.width, canvas.height );
    let unmapped = 0;
    for ( const cell of frame.tiles || [] ) {
        const entry = sprites.get( cell.id );
        if ( !entry ) { unmapped++; continue; }
        const x = cell.x * sw, y = cell.y * sh;
        const light = cell.light === undefined ? 4 : cell.light;
        drawSprite( entry.bg, x, y, sw, sh, light );
        drawSprite( entry.fg, x, y, sw, sh, light );
    }
    const msgs = frame.messages || [];
    if ( JSON.stringify( msgs ) !== JSON.stringify( lastMessages ) ) {
        lastMessages = msgs;
        // Engine messages carry <color_...> markup that the canvas log does not use.
        const clean = s => String( s || '' )
            .replace( /<\/?color(?:_[a-z0-9_]+)?>/gi, '' )
            .replace( /[<>&]/g, c => ( {'<':'&lt;','>':'&gt;','&':'&amp;'} )[c] );
        messagesEl.innerHTML = msgs.map( m =>
            `<div><span class="msg-time">${clean( m.time )}</span> ${clean( m.text )}</div>`
        ).join( '' );
        messagesEl.scrollTop = messagesEl.scrollHeight;
    }
    const when = frame.clock || `turn ${frame.turn || 0}`;
    statusEl.textContent = `${when} · ${( frame.tiles || [] ).length} tiles · ${unmapped} unmapped`;
}

async function main() {
    const { sw, sh } = await loadTileset();
    const scheme = location.protocol === 'https:' ? 'wss' : 'ws';
    const url = `${scheme}://${location.host}/ws/view?room=${encodeURIComponent( ROOM )}`;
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
