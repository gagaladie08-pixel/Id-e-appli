import { useState } from 'react'
import type { ExportFormat } from '../lib/types'
import { FORMAT_HINT, FORMAT_LABEL } from '../lib/exporters'
import { Sheet } from './Sheet'
import { IconDownload, IconFile, IconShare, IconSparkles } from './Icons'

export type ExportScopeKind = 'all' | 'filtered'
export type ExportMode = 'share' | 'download'

interface Props {
  total: number
  filtered: number
  query: string
  busy: boolean
  onClose: () => void
  onRun: (format: ExportFormat, scope: ExportScopeKind, mode: ExportMode) => void
}

const FORMATS: ExportFormat[] = ['pdf', 'csv', 'xlsx', 'json', 'txt']

export function ExportSheet({ total, filtered, query, busy, onClose, onRun }: Props) {
  const [format, setFormat] = useState<ExportFormat>('pdf')
  const [scope, setScope] = useState<ExportScopeKind>('all')

  const count = scope === 'all' ? total : filtered

  return (
    <Sheet
      title="Exporter les métadonnées"
      onClose={onClose}
      footer={
        <>
          <button
            className="btn btn-ghost"
            style={{ flex: 1 }}
            disabled={busy || count === 0}
            onClick={() => onRun(format, scope, 'share')}
          >
            <IconShare size={17} />
            Partager
          </button>
          <button
            className="btn btn-primary"
            style={{ flex: 1.2 }}
            disabled={busy || count === 0}
            onClick={() => onRun(format, scope, 'download')}
          >
            <IconDownload size={17} />
            {busy ? 'Génération…' : 'Télécharger'}
          </button>
        </>
      }
    >
      <div className="formats">
        {FORMATS.map((f) => (
          <button
            key={f}
            className={`format-card${format === f ? ' selected' : ''}`}
            onClick={() => setFormat(f)}
            aria-pressed={format === f}
          >
            <span className="ext">
              {f === 'xlsx' ? <IconSparkles size={15} /> : <IconFile size={15} />}
              {FORMAT_LABEL[f]}
            </span>
            <span className="hint">{FORMAT_HINT[f]}</span>
          </button>
        ))}
      </div>

      <div className="scope">
        <button className={scope === 'all' ? 'active' : ''} onClick={() => setScope('all')}>
          Toute la bibliothèque ({total})
        </button>
        <button
          className={scope === 'filtered' ? 'active' : ''}
          onClick={() => setScope('filtered')}
          disabled={!query}
          style={!query ? { opacity: 0.4 } : undefined}
        >
          Résultat ({filtered})
        </button>
      </div>

      <p className="export-note">
        <IconFile size={15} />
        <span>
          {count} piste{count > 1 ? 's' : ''} — uniquement les métadonnées, jamais les fichiers
          audio. {format === 'pdf' && 'Le PDF est prêt à imprimer ou à envoyer.'}
          {format === 'xlsx' && 'Le classeur contient la liste et les balises brutes.'}
          {format === 'json' && 'L’export JSON conserve tous les champs, inclus les balises natives.'}
        </span>
      </p>
      <div className="spacer-40" />
    </Sheet>
  )
}
