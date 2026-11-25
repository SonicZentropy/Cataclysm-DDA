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
let atlas = null;
let atlasLoading = null;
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

function drawSprite( rect, x, y, w, h, light ) {
    if ( !rect ) return;
    // Sprites are anchored bottom-centre on their cell, and may be larger than
    // one cell (tall walls, large furniture, vehicles).
    const dx = x + Math.round( ( w - rect.w ) / 2 );
    const dy = y + h - rect.h;
    // lit_level: DARK, LOW, BRIGHT_ONLY, LIT, BRIGHT, MEMORIZED, BLANK
    const dim = [0.70, 0.35, 0.20, 0.08, 0, 0.30, 0][light] ?? 0;
    // Modulate the sprite itself. A black overlay per sprite compounds across
    // layered clothing/body/item sprites and turns busy cells black.
    if ( dim > 0 ) {
        ctx.filter = `brightness(${( 1 - dim ).toFixed(3)})`;
    }
    ctx.drawImage( rect.image, rect.x, rect.y, rect.w, rect.h, dx, dy, rect.w, rect.h );
    ctx.filter = 'none';
}

function atlasRect( sid ) {
    if ( !atlas ) return null;
    for ( const r of atlas ) {
        if ( sid >= r.start && sid < r.start + r.count ) {
            const local = sid - r.start;
            const cols = Math.max( 1, Math.floor( r.image.width / r.sw ) );
            return { image: r.image, x: ( local % cols ) * r.sw, y: Math.floor( local / cols ) * r.sh,
                     w: r.sw, h: r.sh };
        }
    }
    return null;
}

function ensureAtlas( list ) {
    if ( atlas || atlasLoading ) return atlasLoading;
    atlasLoading = ( async () => {
        const ranges = [];
        for ( const g of list ) {
            const url = '/' + g.file;
            let img = images.get( url );
            if ( !img ) {
                img = new Image();
                img.src = url;
                await img.decode();
                images.set( url, img );
            }
            ranges.push( { start: g.start, count: g.count, image: img, sw: g.sw, sh: g.sh } );
        }
        atlas = ranges;
    } )();
    return atlasLoading;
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
    const spriteMode = !!( frame.tiles && frame.tiles[0] && frame.tiles[0].sid !== undefined );
    if ( spriteMode && frame.atlas && frame.atlas.length && !atlas ) {
        ensureAtlas( frame.atlas ).then( () => render( frame ) );
        return;
    }
    for ( const cell of frame.tiles || [] ) {
        const light = cell.light === undefined ? 4 : cell.light;
        if ( spriteMode ) {
            const rect = atlasRect( cell.sid );
            if ( !rect ) { unmapped++; continue; }
            drawSprite( rect, cell.x, cell.y, cell.w || sw, cell.h || sh, light );
            continue;
        }
        const entry = sprites.get( cell.id );
        if ( !entry ) { unmapped++; continue; }
        const x = cell.x * sw, y = cell.y * sh;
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

let tilesetLoaded = false;
let tilesetPromise = null;

function ensureTileset() {
    if ( !tilesetPromise ) {
        tilesetPromise = loadTileset().then( r => { tilesetLoaded = true; return r; } );
    }
    return tilesetPromise;
}

function renderImage( data ) {
    const img = new Image();
    img.onload = () => {
        if ( canvas.width !== img.width || canvas.height !== img.height ) {
            canvas.width = img.width;
            canvas.height = img.height;
        }
        canvas.classList.add( 'img-mode' );
        ctx.drawImage( img, 0, 0 );
        window.__spectatorLastFrame = data;
        statusEl.textContent = `live ${img.width}x${img.height}`;
    };
    img.src = data.img;
}

async function main() {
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
        try {
            const data = JSON.parse( e.data );
            if ( data.img ) {
                renderImage( data );
                return;
            }
            if ( !tilesetLoaded ) {
                ensureTileset().then( () => render( data ) );
                return;
            }
            render( data );
        } catch ( err ) { statusEl.textContent = 'bad frame: ' + err.message; }
    };
    ws.onclose = () => { statusEl.textContent = 'disconnected; retrying…'; setTimeout( main, 2000 ); };
    ws.onerror = () => ws.close();
    ensureTileset().catch( e => { statusEl.textContent = 'tileset load failed: ' + e.message; } );
}

window.__spectatorRender = render;
main().catch( e => { statusEl.textContent = 'tileset load failed: ' + e.message; } );
