.pragma library

// Resolución de la carátula de una pista MPRIS.
//
// Casi todos los reproductores mandan la carátula en mpris:artUrl, pero los
// navegadores no la mandan cuando suena un vídeo de YouTube: sólo publican
// xesam:url. En ese caso la carátula sale de la miniatura del vídeo
// (i.ytimg.com), que existe para todos los vídeos.
//
// La lógica vive aquí y no dentro del QML para poder comprobarla con node.

// Normaliza la URL de la carátula: Image necesita un esquema, así que una
// ruta local se convierte en file://.
function normalizeArt(url) {
    const value = String(url || "").trim();
    if (value === "")
        return "";
    return value.indexOf("/") === 0 ? "file://" + value : value;
}

// ID del vídeo a partir de la URL de la página (xesam:url).
function ytIdFromPage(url) {
    const match = /(?:youtube\.com\/watch\?(?:[^#]*&)?v=|youtu\.be\/|youtube\.com\/(?:shorts|embed|live)\/)([A-Za-z0-9_-]{11})/
        .exec(String(url || ""));
    return match ? match[1] : "";
}

// ID del vídeo a partir de la URL de la miniatura (i.ytimg.com/vi/ID/...).
function ytIdFromArt(url) {
    const match = /(?:i\.ytimg\.com|img\.youtube\.com)\/vi(?:_webp)?\/([A-Za-z0-9_-]{11})\//
        .exec(String(url || ""));
    return match ? match[1] : "";
}

// Miniaturas de un vídeo, de mejor a peor. maxresdefault (1280x720) sólo
// existe en los vídeos en HD; mqdefault (320x180, 16:9 sin barras) siempre.
function ytThumbnails(id) {
    const key = String(id || "").trim();
    if (!/^[A-Za-z0-9_-]{11}$/.test(key))
        return [];
    return [
        "https://i.ytimg.com/vi/" + key + "/maxresdefault.jpg",
        "https://i.ytimg.com/vi/" + key + "/mqdefault.jpg"
    ];
}

// Carátulas candidatas de un reproductor: primero la que manda y, si no hay
// o si el reproductor es un navegador con YouTube, la miniatura del vídeo.
function artCandidates(player) {
    const list = [];
    if (!player)
        return list;

    const direct = normalizeArt(player.trackArtUrl);
    if (direct !== "")
        list.push(direct);

    const meta = player.metadata || {};
    const ids = [ytIdFromArt(direct), ytIdFromPage(meta["xesam:url"])];
    for (let i = 0; i < ids.length; ++i) {
        if (ids[i] === "")
            continue;
        const thumbs = ytThumbnails(ids[i]);
        for (let j = 0; j < thumbs.length; ++j) {
            if (list.indexOf(thumbs[j]) === -1)
                list.push(thumbs[j]);
        }
    }
    return list;
}

// Filtra reproductores duplicados de navegadores (p. ej. brave.instance<PID>
// o chromium.instance<PID>) cuando plasma-browser-integration ya expone ese
// mismo PID con carátula, artista y xesam:url completos.
function filterPlayers(players) {
    const raw = players || [];
    const bridgedPids = {};
    for (let i = 0; i < raw.length; ++i) {
        const p = raw[i];
        const meta = p && p.metadata ? p.metadata : null;
        const pid = meta ? meta["kde:pid"] : undefined;
        if (pid !== undefined && pid !== null && String(pid) !== "")
            bridgedPids[String(pid)] = true;
    }

    const out = [];
    for (let i = 0; i < raw.length; ++i) {
        const p = raw[i];
        if (!p)
            continue;
        const bus = String(p.dbusName || "");
        const match = /\.instance(\d+)$/.exec(bus);
        if (match && bridgedPids[match[1]])
            continue;
        out.push(p);
    }
    return out;
}

// Elige el reproductor activo priorizando los que están sonando y traen
// carátula frente a endpoints duplicados sin metadatos de imagen.
function pickPlayer(candidates) {
    const list = candidates || [];
    for (let i = list.length - 1; i >= 0; --i) {
        if (list[i] && list[i].isPlaying && artCandidates(list[i]).length > 0)
            return list[i];
    }
    for (let i = list.length - 1; i >= 0; --i) {
        if (list[i] && list[i].isPlaying)
            return list[i];
    }
    for (let i = list.length - 1; i >= 0; --i) {
        if (list[i] && artCandidates(list[i]).length > 0)
            return list[i];
    }
    return list.length > 0 ? list[list.length - 1] : null;
}
