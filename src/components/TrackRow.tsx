import type { Track } from '../lib/types'
import { formatDuration, formatShort } from '../lib/format'
import { IconMusic } from './Icons'

interface Props {
  track: Track
  index: number
  onSelect: (track: Track) => void
}

export function TrackRow({ track, index, onSelect }: Props) {
  const subParts: string[] = []
  subParts.push(track.artist || 'Artiste inconnu')
  if (track.album) subParts.push(track.album)
  else if (track.year) subParts.push(track.year)

  const format = formatShort(track.container, track.codec, track.fileName)

  return (
    <button
      className="track"
      onClick={() => onSelect(track)}
      style={{ animationDelay: `${Math.min(index, 12) * 22}ms` }}
      aria-label={`${track.title} — ${track.artist || 'artiste inconnu'}`}
    >
      <div className="track-cover">
        {track.cover ? <img src={track.cover} alt="" loading="lazy" /> : <IconMusic size={20} />}
      </div>
      <div className="track-main">
        <div className="track-title">{track.title || track.fileName}</div>
        <div className="track-sub">
          {subParts.map((part, i) => (
            <span key={i}>
              {i > 0 && <span className="dot">·</span>}
              {part}
            </span>
          ))}
        </div>
      </div>
      <div className="track-meta">
        <span className="track-duration">{formatDuration(track.duration)}</span>
        {format && <span className={`badge${track.lossless ? ' lossless' : ''}`}>{format}</span>}
      </div>
    </button>
  )
}
