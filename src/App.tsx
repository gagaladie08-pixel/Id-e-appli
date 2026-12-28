import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import type { ExportFormat, Track } from './lib/types'
import { readTrack, isAudioFile } from './lib/parse'
import { clearTracks, loadTracks, removeTrack, saveTracks } from './lib/storage'
import {
  buildExport,
  downloadBlob,
  shareOrDownload,
} from './lib/exporters'
import { formatBytes, formatLongDuration, plural } from './lib/format'
import { TrackRow } from './components/TrackRow'
import { DetailSheet } from './components/DetailSheet'
import { ExportSheet, type ExportMode, type ExportScopeKind } from './components/ExportSheet'
import {
  IconCheck,
  IconClose,
  IconMusic,
  IconPlus,
  IconSearch,
  IconShare,
  IconWave,
} from './components/Icons'

interface Toast {
  id: number
  message: string
  kind: 'ok' | 'error'
}

const ACCEPT =
  'audio/*,.mp3,.m4a,.m4b,.flac,.wav,.ogg,.oga,.opus,.aac,.wma,.aiff,.aif,.ape,.wv,.dsf,.dff'

export default function App() {
  const [tracks, setTracks] = useState<Track[]>([])
  const [ready, setReady] = useState(false)
  const [query, setQuery] = useState('')
  const [detail, setDetail] = useState<Track | null>(null)
  const [exportOpen, setExportOpen] = useState(false)
  const [exporting, setExporting] = useState(false)
  const [toast, setToast] = useState<Toast | null>(null)
  const [progress, setProgress] = useState<{ done: number; total: number } | null>(null)
  const [dragging, setDragging] = useState(false)
  const inputRef = useRef<HTMLInputElement>(null)
  const toastTimer = useRef<number | null>(null)

  const notify = useCallback((message: string, kind: 'ok' | 'error' = 'ok') => {
    if (toastTimer.current) window.clearTimeout(toastTimer.current)
    setToast({ id: Date.now(), message, kind })
    toastTimer.current = window.setTimeout(() => setToast(null), 3200)
  }, [])

  useEffect(() => {
    loadTracks()
      .then((loaded) => setTracks(loaded))
      .catch(() => setTracks([]))
      .finally(() => setReady(true))
  }, [])

  /* ------------------------------ Import ------------------------------ */

  const addFiles = useCallback(
    async (fileList: FileList | File[]) => {
      const files = Array.from(fileList).filter(isAudioFile)
      if (files.length === 0) {
        notify('Aucun fichier audio reconnu', 'error')
        return
      }

      setProgress({ done: 0, total: files.length })
      const existing = new Set(tracks.map((t) => t.id))
      const added: Track[] = []
      let duplicates = 0
      let failures = 0

      for (let i = 0; i < files.length; i++) {
        const file = files[i]
        try {
          const track = await readTrack(file)
          if (existing.has(track.id)) {
            duplicates++
          } else {
            existing.add(track.id)
            added.push(track)
          }
        } catch {
          failures++
        }
        setProgress({ done: i + 1, total: files.length })
      }

      if (added.length) {
        const merged = [...added, ...tracks].sort((a, b) => b.addedAt - a.addedAt)
        setTracks(merged)
        await saveTracks(added)
      }

      setProgress(null)

      if (added.length) {
        const parts = [`${added.length} ${plural(added.length, 'piste')} ajoutée${added.length > 1 ? 's' : ''}`]
        if (duplicates) parts.push(`${duplicates} déjà présente${duplicates > 1 ? 's' : ''}`)
        if (failures) parts.push(`${failures} illisible${failures > 1 ? 's' : ''}`)
        notify(parts.join(' · '))
      } else if (duplicates && !failures) {
        notify('Ces pistes sont déjà dans la bibliothèque')
      } else {
        notify('Impossible de lire ces fichiers', 'error')
      }
    },
    [tracks, notify],
  )

  const onInputChange = (e: React.ChangeEvent<HTMLInputElement>) => {
    if (e.target.files?.length) void addFiles(e.target.files)
    e.target.value = ''
  }

  /* ----------------------------- Recherche ---------------------------- */

  const visible = useMemo(() => {
    const q = query.trim().toLowerCase()
    if (!q) return tracks
    const terms = q.split(/\s+/)
    return tracks.filter((t) => {
      const haystack = [
        t.title,
        t.artist,
        t.albumArtist,
        t.album,
        t.genre,
        t.year,
        t.fileName,
        t.composer,
        t.label,
        t.isrc,
        t.comment,
      ]
        .join(' ')
        .toLowerCase()
      return terms.every((term) => haystack.includes(term))
    })
  }, [tracks, query])

  const totalDuration = useMemo(
    () => tracks.reduce((sum, t) => sum + (t.duration || 0), 0),
    [tracks],
  )
  const totalSize = useMemo(() => tracks.reduce((sum, t) => sum + (t.fileSize || 0), 0), [tracks])

  /* ------------------------------ Actions ----------------------------- */

  const handleDelete = async (track: Track) => {
    if (!window.confirm(`Retirer « ${track.title || track.fileName} » de la bibliothèque ?`)) return
    setTracks((prev) => prev.filter((t) => t.id !== track.id))
    setDetail(null)
    await removeTrack(track.id)
    notify('Piste retirée')
  }

  const handleClear = async () => {
    if (!window.confirm('Vider toute la bibliothèque ? Les fichiers audio ne sont pas touchés.')) return
    setTracks([])
    await clearTracks()
    notify('Bibliothèque vidée')
  }

  const runExport = async (format: ExportFormat, scope: ExportScopeKind, mode: ExportMode) => {
    const list = scope === 'all' ? tracks : visible
    if (!list.length) return
    setExporting(true)
    try {
      const { blob, filename } = await buildExport(format, list, query.trim())
      if (mode === 'share') {
        const result = await shareOrDownload(blob, filename)
        notify(result === 'shared' ? 'Partage lancé' : `Fichier ${filename} enregistré`)
      } else {
        downloadBlob(blob, filename)
        notify(`${filename} téléchargé`)
      }
      setExportOpen(false)
    } catch (err) {
      if ((err as DOMException)?.name !== 'AbortError') {
        notify('Export impossible, réessayez', 'error')
      }
    } finally {
      setExporting(false)
    }
  }

  /* -------------------------------- Rendu ----------------------------- */

  return (
    <div
      className="app"
      onDragOver={(e) => {
        e.preventDefault()
        setDragging(true)
      }}
      onDragLeave={() => setDragging(false)}
      onDrop={(e) => {
        e.preventDefault()
        setDragging(false)
        if (e.dataTransfer.files?.length) void addFiles(e.dataTransfer.files)
      }}
    >
      <input
        ref={inputRef}
        type="file"
        accept={ACCEPT}
        multiple
        onChange={onInputChange}
        style={{ display: 'none' }}
        aria-hidden="true"
        tabIndex={-1}
      />

      <header className="topbar">
        <div className="brand">
          <div className="brand-mark">
            <IconWave size={20} />
          </div>
          <div className="brand-text">
            <h1>Sonothèque</h1>
            <p>Métadonnées de votre musique</p>
          </div>
        </div>

        {tracks.length > 0 && (
          <div className="search">
            <IconSearch size={18} />
            <input
              type="search"
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              placeholder="Rechercher un titre, un artiste, un album…"
              aria-label="Rechercher"
              enterKeyHint="search"
            />
            {query && (
              <button className="search-clear" onClick={() => setQuery('')} aria-label="Effacer">
                <IconClose size={14} />
              </button>
            )}
          </div>
        )}

        {tracks.length > 0 && (
          <div className="stats">
            <div className="stat">
              <b>{tracks.length}</b>
              <span>{plural(tracks.length, 'piste')}</span>
            </div>
            <div className="stat">
              <b>{formatLongDuration(totalDuration)}</b>
              <span>durée</span>
            </div>
            <div className="stat">
              <b>{formatBytes(totalSize)}</b>
              <span>taille</span>
            </div>
          </div>
        )}
      </header>

      {ready && tracks.length === 0 && (
        <section className="empty">
          <div className="empty-art">
            <IconMusic size={50} />
          </div>
          <h2>Votre bibliothèque est vide</h2>
          <p>
            Ajoutez des fichiers audio : Sonothèque lit leurs métadonnées (titre, artiste, album,
            format…) et les conserve ici.
          </p>

          <div className="steps">
            <div className="step">
              <span className="step-num">1</span>
              <div>
                <p>Choisissez vos fichiers musicaux</p>
                <p className="small">MP3, FLAC, M4A, WAV, OGG, OPUS, AIFF…</p>
              </div>
            </div>
            <div className="step">
              <span className="step-num">2</span>
              <div>
                <p>Les métadonnées sont extraites</p>
                <p className="small">Tout est stocké sur votre appareil, rien n’est envoyé</p>
              </div>
            </div>
            <div className="step">
              <span className="step-num">3</span>
              <div>
                <p>Partagez la liste en PDF ou Excel</p>
                <p className="small">PDF, CSV, Excel, JSON ou texte</p>
              </div>
            </div>
          </div>

          <button className="btn btn-primary btn-block" onClick={() => inputRef.current?.click()}>
            <IconPlus size={18} />
            Ajouter des musiques
          </button>
        </section>
      )}

      {tracks.length > 0 && (
        <>
          <div className="list-head">
            <h2>
              {query
                ? `${visible.length} ${plural(visible.length, 'résultat')}`
                : `${tracks.length} ${plural(tracks.length, 'piste')}`}
            </h2>
            <button className="link" onClick={handleClear}>
              Vider
            </button>
          </div>

          <div className="tracks">
            {visible.map((track, index) => (
              <TrackRow key={track.id} track={track} index={index} onSelect={setDetail} />
            ))}
          </div>

          {visible.length === 0 && (
            <div className="empty" style={{ paddingTop: 40 }}>
              <div className="empty-art" style={{ width: 76, height: 76, borderRadius: 22 }}>
                <IconSearch size={32} />
              </div>
              <h2 style={{ fontSize: 17 }}>Aucun résultat</h2>
              <p style={{ fontSize: 13.5 }}>Essayez un autre mot-clé ou effacez la recherche.</p>
              <button className="btn btn-ghost" onClick={() => setQuery('')}>
                Effacer la recherche
              </button>
            </div>
          )}
        </>
      )}

      {dragging && (
        <div
          style={{
            position: 'fixed',
            inset: 0,
            zIndex: 80,
            background: 'rgba(124,92,255,0.16)',
            border: '2px dashed rgba(169,140,255,0.7)',
            display: 'grid',
            placeItems: 'center',
            pointerEvents: 'none',
            fontWeight: 700,
          }}
        >
          Déposez vos fichiers audio
        </div>
      )}

      <div className="actionbar">
        <button className="btn btn-ghost" onClick={() => setExportOpen(true)} disabled={!tracks.length}>
          <IconShare size={18} />
          Exporter
        </button>
        <button className="btn btn-primary" onClick={() => inputRef.current?.click()}>
          <IconPlus size={18} />
          Ajouter
        </button>
      </div>

      {progress && (
        <div className="progress-pill">
          <span className="spinner" />
          Analyse {progress.done}/{progress.total}
        </div>
      )}

      {detail && (
        <DetailSheet
          track={detail}
          onClose={() => setDetail(null)}
          onDelete={handleDelete}
          notify={notify}
        />
      )}

      {exportOpen && (
        <ExportSheet
          total={tracks.length}
          filtered={visible.length}
          query={query.trim()}
          busy={exporting}
          onClose={() => setExportOpen(false)}
          onRun={runExport}
        />
      )}

      {toast && (
        <div className={`toast ${toast.kind}`} key={toast.id} role="status">
          {toast.kind === 'ok' ? <IconCheck size={16} /> : <IconClose size={16} />}
          {toast.message}
        </div>
      )}
    </div>
  )
}
