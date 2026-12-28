export function formatDuration(seconds: number): string {
  if (!seconds || !Number.isFinite(seconds) || seconds <= 0) return '—'
  const total = Math.round(seconds)
  const h = Math.floor(total / 3600)
  const m = Math.floor((total % 3600) / 60)
  const s = total % 60
  if (h > 0) return `${h}:${String(m).padStart(2, '0')}:${String(s).padStart(2, '0')}`
  return `${m}:${String(s).padStart(2, '0')}`
}

export function formatLongDuration(seconds: number): string {
  if (!seconds || !Number.isFinite(seconds) || seconds <= 0) return '0 min'
  const total = Math.round(seconds)
  const h = Math.floor(total / 3600)
  const m = Math.round((total % 3600) / 60)
  if (h > 0) return `${h} h ${String(m).padStart(2, '0')} min`
  if (m > 0) return `${m} min`
  return `${total} s`
}

export function formatBytes(bytes: number): string {
  if (!bytes || bytes <= 0) return '—'
  const units = ['o', 'Ko', 'Mo', 'Go']
  let value = bytes
  let i = 0
  while (value >= 1024 && i < units.length - 1) {
    value /= 1024
    i++
  }
  return `${value.toFixed(value >= 10 || i === 0 ? 0 : 1)} ${units[i]}`
}

export function formatBitrate(bps: number): string {
  if (!bps) return '—'
  return `${Math.round(bps / 1000)} kbps`
}

export function formatSampleRate(hz: number): string {
  if (!hz) return '—'
  return `${(hz / 1000).toFixed(hz % 1000 === 0 ? 0 : 1)} kHz`
}

/** Libellé de format court et lisible (MP3, FLAC, M4A…) */
export function formatShort(container: string, codec: string, fileName: string): string {
  const c = `${container} ${codec}`.toLowerCase()
  if (c.includes('flac')) return 'FLAC'
  if (c.includes('mp4') || c.includes('m4a') || c.includes('aac')) return 'M4A'
  if (c.includes('opus')) return 'OPUS'
  if (c.includes('vorbis') || c.includes('ogg')) return 'OGG'
  if (c.includes('wav') || c.includes('riff')) return 'WAV'
  if (c.includes('mpeg') || c.includes('mp3')) return 'MP3'
  if (c.includes('aiff')) return 'AIFF'
  if (c.includes('asf') || c.includes('wma')) return 'WMA'
  if (c.includes('matroska') || c.includes('webm')) return 'WEBM'
  const ext = fileName.split('.').pop()
  return (container || ext || '').toUpperCase()
}

export function formatDate(ts: number): string {
  return new Date(ts).toLocaleDateString('fr-FR', {
    day: '2-digit',
    month: 'short',
    year: 'numeric',
  })
}

export function todayStamp(): string {
  const d = new Date()
  const p = (n: number) => String(n).padStart(2, '0')
  return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}`
}

export function plural(count: number, singular: string, pluralWord?: string): string {
  return count > 1 ? (pluralWord ?? `${singular}s`) : singular
}
