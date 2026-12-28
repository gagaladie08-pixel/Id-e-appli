import { useState } from 'react'
import type { Track } from '../lib/types'
import {
  formatBitrate,
  formatBytes,
  formatDate,
  formatDuration,
  formatSampleRate,
} from '../lib/format'
import { buildTxt, shareOrDownload } from '../lib/exporters'
import { Sheet } from './Sheet'
import {
  IconChevron,
  IconCopy,
  IconMusic,
  IconShare,
  IconTrash,
  IconWave,
} from './Icons'

interface Props {
  track: Track
  onClose: () => void
  onDelete: (track: Track) => void
  notify: (message: string, kind?: 'ok' | 'error') => void
}

export function DetailSheet({ track, onClose, onDelete, notify }: Props) {
  const [showRaw, setShowRaw] = useState(false)

  const common: [string, string][] = [
    ['Titre', track.title],
    ['Artiste', track.artist],
    ['Artiste album', track.albumArtist],
    ['Album', track.album],
    ['Piste', track.trackNo],
    ['Disque', track.discNo],
    ['Année', track.year],
    ['Genre', track.genre],
    ['Compositeur', track.composer],
    ['Label', track.label],
    ['ISRC', track.isrc],
    ['BPM', track.bpm],
    ['Commentaire', track.comment],
  ].filter(([, value]) => Boolean(value)) as [string, string][]

  const audio: [string, string][] = [
    ['Durée', formatDuration(track.duration)],
    ['Codec', track.codec],
    ['Conteneur', track.container],
    ['Débit', formatBitrate(track.bitrate)],
    ['Échantillonnage', formatSampleRate(track.sampleRate)],
    ['Canaux', track.channels ? `${track.channels}${track.channels === 2 ? ' (stéréo)' : track.channels === 1 ? ' (mono)' : ''}` : ''],
    ['Sans perte', track.lossless ? 'Oui' : 'Non'],
  ].filter(([, value]) => Boolean(value) && value !== '—') as [string, string][]

  const file: [string, string][] = [
    ['Nom du fichier', track.fileName],
    ['Type MIME', track.fileType],
    ['Taille', formatBytes(track.fileSize)],
    ['Ajouté le', formatDate(track.addedAt)],
    ['Balises', `${track.rawTags.length}`],
  ]

  const copy = async () => {
    try {
      await navigator.clipboard.writeText(buildTxt([track], ''))
      notify('Métadonnées copiées')
    } catch {
      notify('Copie impossible sur cet appareil', 'error')
    }
  }

  const share = async () => {
    const text = buildTxt([track], '')
    const blob = new Blob([text], { type: 'text/plain;charset=utf-8' })
    const filename = `${(track.artist || 'piste').replace(/[^\p{L}\p{N}]+/gu, '-')}-${track.title
      .replace(/[^\p{L}\p{N}]+/gu, '-')
      .replace(/^-|-$/g, '') || 'metadonnees'}.txt`
    try {
      await shareOrDownload(blob, filename)
    } catch {
      /* partage annulé */
    }
  }

  return (
    <Sheet
      title="Détail de la piste"
      onClose={onClose}
      footer={
        <>
          <button className="btn btn-ghost" style={{ flex: 1 }} onClick={copy}>
            <IconCopy size={17} />
            Copier
          </button>
          <button className="btn btn-primary" style={{ flex: 1.2 }} onClick={share}>
            <IconShare size={17} />
            Partager
          </button>
        </>
      }
    >
      <div className="detail-hero">
        <div className="detail-cover">
          {track.cover ? <img src={track.cover} alt="" /> : <IconMusic size={30} />}
        </div>
        <div className="detail-hero-text">
          <h4>{track.title || track.fileName}</h4>
          <p>{track.artist || 'Artiste inconnu'}</p>
          <div className="chips">
            {track.container && <span className="chip">{track.container.toUpperCase()}</span>}
            {track.lossless && <span className="chip">Sans perte</span>}
            {track.duration > 0 && <span className="chip">{formatDuration(track.duration)}</span>}
            {track.year && <span className="chip">{track.year}</span>}
          </div>
        </div>
      </div>

      <div className="meta-section">
        <h5>Métadonnées</h5>
        <div className="meta-grid">
          {common.map(([label, value]) => (
            <div className="meta-row" key={label}>
              <span className="label">{label}</span>
              <span className="value">{value}</span>
            </div>
          ))}
          {common.length === 0 && (
            <div className="meta-row">
              <span className="value">Aucune métadonnée commune trouvée</span>
            </div>
          )}
        </div>
      </div>

      <div className="meta-section">
        <h5>Audio</h5>
        <div className="meta-grid">
          {audio.map(([label, value]) => (
            <div className="meta-row" key={label}>
              <span className="label">{label}</span>
              <span className="value">{value}</span>
            </div>
          ))}
        </div>
      </div>

      <div className="meta-section">
        <h5>Fichier</h5>
        <div className="meta-grid">
          {file.map(([label, value]) => (
            <div className="meta-row" key={label}>
              <span className="label">{label}</span>
              <span className="value" style={label === 'Nom du fichier' ? { wordBreak: 'break-all' } : undefined}>
                {value}
              </span>
            </div>
          ))}
        </div>
      </div>

      <button
        className={`raw-toggle${showRaw ? ' open' : ''}`}
        onClick={() => setShowRaw((v) => !v)}
        aria-expanded={showRaw}
      >
        <span style={{ display: 'flex', alignItems: 'center', gap: 9 }}>
          <IconWave size={17} />
          Balises brutes ({track.rawTags.length})
        </span>
        <IconChevron size={16} />
      </button>

      {showRaw && (
        <div className="raw-list">
          {track.rawTags.length === 0 && (
            <div className="raw-item">
              <span className="kval">Aucune balise native détectée dans ce fichier.</span>
            </div>
          )}
          {track.rawTags.map((tag, i) => (
            <div className="raw-item" key={`${tag.id}-${i}`}>
              <span className="kid">{tag.id}</span>
              <span className="kval">{tag.value}</span>
            </div>
          ))}
        </div>
      )}

      <button
        className="btn btn-ghost btn-block"
        style={{ marginTop: 18, color: 'var(--danger)' }}
        onClick={() => onDelete(track)}
      >
        <IconTrash size={17} />
        Retirer de la bibliothèque
      </button>
      <div className="spacer-40" />
    </Sheet>
  )
}
