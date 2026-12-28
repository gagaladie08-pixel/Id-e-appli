import { parseBlob, parseBuffer, type IAudioMetadata } from 'music-metadata'
import type { RawTag, Track } from './types'

const AUDIO_EXT = [
  'mp3', 'm4a', 'aac', 'flac', 'wav', 'ogg', 'oga', 'opus', 'wma', 'aiff', 'aif',
  'alac', 'm4b', 'mp4', 'm4v', 'ape', 'wv', 'dsf', 'dff', 'caf', 'amr', 'mid', 'midi',
]

export function isAudioFile(file: File): boolean {
  if (file.type.startsWith('audio/') || file.type === 'video/mp4') return true
  const ext = file.name.split('.').pop()?.toLowerCase() ?? ''
  return AUDIO_EXT.includes(ext)
}

/** Utilise le nom de fichier comme titre de secours : "01 - Artiste - Titre.mp3" */
function guessFromFileName(fileName: string): { title: string; artist: string } {
  const base = fileName.replace(/\.[^.]+$/, '').trim()
  const cleaned = base.replace(/^\d{1,3}[\s._-]+/, '')
  const parts = cleaned.split(/\s+[-–—]\s+/)
  if (parts.length >= 2) {
    return { artist: parts[0].trim(), title: parts.slice(1).join(' - ').trim() }
  }
  return { title: cleaned || base, artist: '' }
}

function stringifyNativeValue(value: unknown): string {
  if (value === null || value === undefined) return ''
  if (typeof value === 'string') return value
  if (typeof value === 'number' || typeof value === 'boolean') return String(value)
  if (value instanceof Uint8Array || value instanceof ArrayBuffer) {
    const size = value instanceof Uint8Array ? value.byteLength : value.byteLength
    return `[données binaires · ${size} octets]`
  }
  if (Array.isArray(value)) return value.map(stringifyNativeValue).join(', ')
  if (typeof value === 'object') {
    const obj = value as Record<string, unknown>
    // Pictures & structures complexes
    if ('data' in obj || 'format' in obj) {
      const fmt = typeof obj.format === 'string' ? obj.format : 'image'
      const len = (() => {
        const d = obj.data
        if (d instanceof Uint8Array) return d.byteLength
        if (typeof d === 'string') return d.length
        return 0
      })()
      return `[${fmt}${len ? ` · ${len} octets` : ''}]`
    }
    try {
      const json = JSON.stringify(obj)
      return json.length > 300 ? `${json.slice(0, 300)}…` : json
    } catch {
      return String(obj)
    }
  }
  return String(value)
}

function flattenNative(metadata: IAudioMetadata): RawTag[] {
  const out: RawTag[] = []
  const seen = new Set<string>()
  const native = metadata.native ?? {}
  for (const tagType of Object.keys(native)) {
    for (const tag of native[tagType] ?? []) {
      const value = stringifyNativeValue((tag as { value?: unknown }).value)
      if (!value) continue
      const id = String((tag as { id?: string }).id ?? '')
      const key = `${tagType}|${id}|${value}`
      if (seen.has(key)) continue
      seen.add(key)
      out.push({ id: id || 'tag', value })
    }
  }
  return out
}

function trackNumber(no: number | null | undefined, of: number | null | undefined): string {
  if (!no) return ''
  return of ? `${no}/${of}` : String(no)
}

/** Crée une miniature (data URL) à partir de l'image de couverture. */
async function makeThumbnail(pictures: IAudioMetadata['common']['picture']): Promise<string | undefined> {
  if (!pictures?.length) return undefined
  const best = [...pictures].sort((a, b) => (b.data?.length ?? 0) - (a.data?.length ?? 0))[0]
  if (!best?.data) return undefined
  const bytes = best.data instanceof Uint8Array ? best.data : new Uint8Array(best.data as ArrayBuffer)
  if (!bytes.byteLength) return undefined
  const blob = new Blob([bytes as unknown as BlobPart], { type: best.format || 'image/jpeg' })
  const url = URL.createObjectURL(blob)
  try {
    const img = await loadImage(url)
    const size = 160
    const canvas = document.createElement('canvas')
    const ratio = Math.min(size / img.width, size / img.height, 1)
    canvas.width = Math.max(1, Math.round(img.width * ratio))
    canvas.height = Math.max(1, Math.round(img.height * ratio))
    const ctx = canvas.getContext('2d')
    if (!ctx) return undefined
    ctx.drawImage(img, 0, 0, canvas.width, canvas.height)
    return canvas.toDataURL('image/jpeg', 0.78)
  } catch {
    return undefined
  } finally {
    URL.revokeObjectURL(url)
  }
}

function loadImage(src: string): Promise<HTMLImageElement> {
  return new Promise((resolve, reject) => {
    const img = new Image()
    img.onload = () => resolve(img)
    img.onerror = () => reject(new Error('image illisible'))
    img.src = src
  })
}

/** Durée de secours via un élément audio (si les tags ne la donnent pas). */
function durationFromAudio(file: File): Promise<number> {
  return new Promise((resolve) => {
    const url = URL.createObjectURL(file)
    const audio = document.createElement('audio')
    let done = false
    const finish = (value: number) => {
      if (done) return
      done = true
      audio.removeAttribute('src')
      URL.revokeObjectURL(url)
      resolve(value)
    }
    audio.preload = 'metadata'
    audio.onloadedmetadata = () => finish(Number.isFinite(audio.duration) ? audio.duration : 0)
    audio.onerror = () => finish(0)
    setTimeout(() => finish(Number.isFinite(audio.duration) ? audio.duration : 0), 8000)
    audio.src = url
  })
}

async function parseMetadata(file: File): Promise<IAudioMetadata> {
  try {
    return await parseBlob(file, { duration: true, skipCovers: false })
  } catch {
    // Repli : on lit le début du fichier (les tags sont presque toujours au début)
    const head = await file.slice(0, Math.min(file.size, 2 * 1024 * 1024)).arrayBuffer()
    return await parseBuffer(new Uint8Array(head), { mimeType: file.type || undefined, size: file.size }, {
      duration: false,
      skipCovers: false,
    })
  }
}

export function makeId(fileName: string, size: number): string {
  const input = `${fileName}::${size}`
  let hash = 5381
  for (let i = 0; i < input.length; i++) {
    hash = ((hash << 5) + hash + input.charCodeAt(i)) | 0
  }
  return `t${(hash >>> 0).toString(36)}-${size.toString(36)}`
}

/** Lit un fichier audio et renvoie ses métadonnées complètes ("tel quel"). */
export async function readTrack(file: File): Promise<Track> {
  const guessed = guessFromFileName(file.name)
  const base: Track = {
    id: makeId(file.name, file.size),
    fileName: file.name,
    fileSize: file.size,
    fileType: file.type || file.name.split('.').pop()?.toUpperCase() || '',
    title: guessed.title,
    artist: guessed.artist,
    albumArtist: '',
    album: '',
    trackNo: '',
    discNo: '',
    year: '',
    genre: '',
    composer: '',
    comment: '',
    isrc: '',
    label: '',
    bpm: '',
    duration: 0,
    bitrate: 0,
    sampleRate: 0,
    channels: 0,
    codec: '',
    container: '',
    lossless: false,
    rawTags: [],
    addedAt: Date.now(),
  }

  let metadata: IAudioMetadata | undefined
  try {
    metadata = await parseMetadata(file)
  } catch {
    metadata = undefined
  }

  if (!metadata) {
    return { ...base, duration: await durationFromAudio(file) }
  }

  const c = metadata.common ?? ({} as IAudioMetadata['common'])
  const f = metadata.format ?? ({} as IAudioMetadata['format'])

  const track: Track = {
    ...base,
    title: (c.title || base.title || '').trim() || guessed.title,
    artist: (c.artist || c.artists?.join(', ') || base.artist || '').trim(),
    albumArtist: (c.albumArtist || c.albumArtists?.join(', ') || '').trim(),
    album: (c.album || '').trim(),
    trackNo: trackNumber(c.trackNumber, c.trackTotal),
    discNo: trackNumber(c.discNumber, c.discTotal),
    year: String(c.year ?? '').trim(),
    genre: (c.genres ?? []).join(', '),
    composer: (c.composers ?? []).join(', '),
    comment: (c.comments ?? [])
      .map((entry) => entry.text ?? '')
      .filter(Boolean)
      .join(' · '),
    isrc: (c.isrcs ?? []).join(', '),
    label: (c.labels ?? []).join(', '),
    bpm: c.bpm ? String(Math.round(c.bpm)) : '',
    duration: typeof f.duration === 'number' ? f.duration : 0,
    bitrate: typeof f.bitrate === 'number' ? f.bitrate : 0,
    sampleRate: typeof f.sampleRate === 'number' ? f.sampleRate : 0,
    channels: typeof f.numberOfChannels === 'number' ? f.numberOfChannels : 0,
    codec: f.codec || f.codecProfile || '',
    container: f.container || '',
    lossless: Boolean(f.lossless),
    rawTags: flattenNative(metadata),
    addedAt: Date.now(),
  }

  if (!track.duration) {
    track.duration = await durationFromAudio(file)
  }

  try {
    track.cover = await makeThumbnail(c.picture)
  } catch {
    track.cover = undefined
  }

  return track
}
