import { jsPDF } from 'jspdf'
import autoTable from 'jspdf-autotable'
import type { Track, ExportFormat } from './types'
import {
  formatBitrate,
  formatBytes,
  formatDuration,
  formatLongDuration,
  formatSampleRate,
  formatShort,
  todayStamp,
} from './format'

/* ------------------------------------------------------------------ */
/* Tableau commun (colonnes "métadonnées essentielles")                */
/* ------------------------------------------------------------------ */

export const TABLE_HEADERS = [
  'N°',
  'Titre',
  'Artiste',
  'Album',
  'Année',
  'Durée',
  'Genre',
  'Format',
] as const

export function toTableRow(track: Track, index: number): (string | number)[] {
  return [
    index + 1,
    track.title || track.fileName,
    track.artist || '—',
    track.album || '—',
    track.year || '—',
    formatDuration(track.duration),
    track.genre || '—',
    [
      formatShort(track.container, track.codec, track.fileName),
      track.lossless ? 'lossless' : track.bitrate ? `${Math.round(track.bitrate / 1000)}k` : '',
    ]
      .filter(Boolean)
      .join(' ') || '—',
  ]
}

/* ------------------------------------------------------------------ */
/* CSV                                                                 */
/* ------------------------------------------------------------------ */

function csvCell(value: string | number): string {
  const str = String(value ?? '')
  if (/[";\n\r]/.test(str)) return `"${str.replace(/"/g, '""')}"`
  return str
}

export function buildCsv(tracks: Track[]): string {
  const lines: string[] = []
  lines.push(TABLE_HEADERS.map(csvCell).join(';'))
  tracks.forEach((track, i) => {
    lines.push(toTableRow(track, i).map(csvCell).join(';'))
  })
  return `\uFEFF${lines.join('\r\n')}`
}

/* ------------------------------------------------------------------ */
/* Excel (.xlsx)                                                       */
/* ------------------------------------------------------------------ */

export async function buildXlsx(tracks: Track[]): Promise<Blob> {
  const XLSX = await import('xlsx')
  const aoa: (string | number)[][] = [
    [...TABLE_HEADERS],
    ...tracks.map((track, i) => toTableRow(track, i)),
  ]
  const sheet = XLSX.utils.aoa_to_sheet(aoa)
  sheet['!cols'] = [
    { wch: 5 },
    { wch: 40 },
    { wch: 26 },
    { wch: 26 },
    { wch: 8 },
    { wch: 9 },
    { wch: 20 },
    { wch: 16 },
  ]
  const book = XLSX.utils.book_new()
  XLSX.utils.book_append_sheet(book, sheet, 'Bibliothèque')

  // Feuille 2 : détail complet des tags natifs
  const detail: (string | number)[][] = [
    ['Fichier', 'Tag natif', 'Valeur'],
    ...tracks.flatMap((track) =>
      track.rawTags.map((tag) => [track.fileName, tag.id, tag.value] as (string | number)[]),
    ),
  ]
  const detailSheet = XLSX.utils.aoa_to_sheet(detail)
  detailSheet['!cols'] = [{ wch: 38 }, { wch: 22 }, { wch: 70 }]
  XLSX.utils.book_append_sheet(book, detailSheet, 'Tags bruts')

  const out = XLSX.write(book, { bookType: 'xlsx', type: 'array' }) as ArrayBuffer
  return new Blob([out], {
    type: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  })
}

/* ------------------------------------------------------------------ */
/* JSON (données brutes complètes)                                     */
/* ------------------------------------------------------------------ */

export function buildJson(tracks: Track[], query: string): string {
  return JSON.stringify(
    {
      application: 'Sonothèque',
      genere: new Date().toISOString(),
      filtre: query || null,
      nombreDePistes: tracks.length,
      dureeTotaleSecondes: Math.round(tracks.reduce((sum, t) => sum + t.duration, 0)),
      pistes: tracks,
    },
    null,
    2,
  )
}

/* ------------------------------------------------------------------ */
/* TXT (lisible, "tel quel")                                           */
/* ------------------------------------------------------------------ */

function pad(label: string, value: string): string {
  const lbl = `${label} :`.padEnd(22, ' ')
  return `${lbl}${value}`
}

export function buildTxt(tracks: Track[], query: string): string {
  const date = new Date().toLocaleString('fr-FR')
  const total = tracks.reduce((sum, t) => sum + t.duration, 0)
  const out: string[] = []
  out.push('='.repeat(64))
  out.push('  SONOTHÈQUE — MÉTADONNÉES DE LA BIBLIOTHÈQUE MUSICALE')
  out.push('='.repeat(64))
  out.push(pad('Généré le', date))
  out.push(pad('Nombre de pistes', String(tracks.length)))
  out.push(pad('Durée totale', formatLongDuration(total)))
  if (query) out.push(pad('Recherche', query))
  out.push('')

  tracks.forEach((track, i) => {
    out.push('-'.repeat(64))
    out.push(`${String(i + 1).padStart(3, ' ')}. ${track.title || track.fileName}`)
    out.push('-'.repeat(64))
    const rows: [string, string][] = [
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
      ['Durée', formatDuration(track.duration)],
      ['Codec', track.codec],
      ['Conteneur', track.container],
      ['Débit', formatBitrate(track.bitrate)],
      ['Échantillonnage', formatSampleRate(track.sampleRate)],
      ['Canaux', track.channels ? String(track.channels) : ''],
      ['Sans perte', track.lossless ? 'oui' : 'non'],
      ['Fichier', track.fileName],
      ['Taille', formatBytes(track.fileSize)],
      ['Commentaire', track.comment],
    ]
    for (const [label, value] of rows) {
      if (value) out.push(pad(label, value))
    }
    if (track.rawTags.length) {
      out.push('')
      out.push('  Balises natives :')
      for (const tag of track.rawTags) {
        out.push(`    ${tag.id} = ${tag.value}`)
      }
    }
    out.push('')
  })

  out.push('='.repeat(64))
  out.push('Généré avec Sonothèque')
  return out.join('\n')
}

/* ------------------------------------------------------------------ */
/* PDF                                                                 */
/* ------------------------------------------------------------------ */

/** jsPDF (polices standard) ne gère que le Latin-1 : on normalise. */
function safe(text: string): string {
  return String(text ?? '')
    .replace(/[\u2018\u2019]/g, "'")
    .replace(/[\u201C\u201D]/g, '"')
    .replace(/[\u2013\u2014]/g, '-')
    .replace(/\u2026/g, '...')
    .replace(/\u00b7/g, '-')
    .replace(/[\u2022\u25CF]/g, '-')
    .replace(/[^\x09\x0A\x0D\x20-\x7E\u00A0-\u00FF]/g, '?')
}

export function buildPdf(tracks: Track[], query: string): Blob {
  const doc = new jsPDF({ unit: 'mm', format: 'a4', orientation: 'portrait' })
  const pageWidth = doc.internal.pageSize.getWidth()
  const margin = 12
  const totalDuration = tracks.reduce((sum, t) => sum + t.duration, 0)

  // En-tête
  doc.setFillColor(14, 14, 24)
  doc.rect(0, 0, pageWidth, 34, 'F')
  doc.setFillColor(124, 92, 255)
  doc.rect(0, 34, pageWidth, 1.6, 'F')

  doc.setTextColor(255, 255, 255)
  doc.setFont('helvetica', 'bold')
  doc.setFontSize(19)
  doc.text('SONOTHEQUE', margin, 15)

  doc.setFont('helvetica', 'normal')
  doc.setFontSize(9.5)
  doc.setTextColor(198, 194, 220)
  doc.text('Metadonnees de la bibliotheque musicale', margin, 22)

  doc.setFontSize(8.5)
  doc.text(
    safe(
      `${new Date().toLocaleDateString('fr-FR')}  -  ${tracks.length} piste(s)  -  ${formatLongDuration(totalDuration)}`,
    ),
    pageWidth - margin,
    15,
    { align: 'right' },
  )
  if (query) {
    doc.text(safe(`Recherche : ${query}`), pageWidth - margin, 22, { align: 'right' })
  }

  const body = tracks.map((track, i) => {
    const row = toTableRow(track, i)
    return row.map((cell) => safe(String(cell)))
  })

  autoTable(doc, {
    head: [[...TABLE_HEADERS]],
    body,
    startY: 42,
    margin: { left: margin, right: margin, bottom: 18 },
    styles: {
      font: 'helvetica',
      fontSize: 8,
      cellPadding: { top: 2, right: 1.6, bottom: 2, left: 1.6 },
      textColor: [34, 34, 46],
      lineColor: [228, 228, 236],
      lineWidth: 0.1,
      overflow: 'linebreak',
    },
    headStyles: {
      fillColor: [124, 92, 255],
      textColor: [255, 255, 255],
      fontStyle: 'bold',
      fontSize: 8.2,
      halign: 'left',
    },
    alternateRowStyles: { fillColor: [246, 245, 252] },
    columnStyles: {
      0: { cellWidth: 9, halign: 'right', textColor: [130, 130, 150] },
      1: { cellWidth: 45, fontStyle: 'bold' },
      2: { cellWidth: 35 },
      3: { cellWidth: 35 },
      4: { cellWidth: 12, halign: 'center' },
      5: { cellWidth: 14, halign: 'right' },
      6: { cellWidth: 21 },
      7: { cellWidth: 15 },
    },
    didDrawPage: () => {
      const pageNumber = doc.getNumberOfPages()
      doc.setFont('helvetica', 'normal')
      doc.setFontSize(7.5)
      doc.setTextColor(140, 140, 158)
      doc.text('Sonotheque - donnees extraites des fichiers audio', margin, 289)
      doc.text(`Page ${pageNumber}`, pageWidth - margin, 289, { align: 'right' })
    },
  })

  return doc.output('blob')
}

/* ------------------------------------------------------------------ */
/* Génération + partage / téléchargement                               */
/* ------------------------------------------------------------------ */

const MIME: Record<ExportFormat, string> = {
  pdf: 'application/pdf',
  csv: 'text/csv;charset=utf-8',
  xlsx: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  json: 'application/json',
  txt: 'text/plain;charset=utf-8',
}

export const FORMAT_LABEL: Record<ExportFormat, string> = {
  pdf: 'PDF',
  csv: 'CSV',
  xlsx: 'Excel',
  json: 'JSON',
  txt: 'Texte',
}

export const FORMAT_HINT: Record<ExportFormat, string> = {
  pdf: 'Document propre à imprimer ou partager',
  csv: 'Tableau universel (Excel, Sheets…)',
  xlsx: 'Classeur Excel avec 2 feuilles',
  json: 'Données brutes complètes',
  txt: 'Fiche lisible par piste',
}

export async function buildExport(
  format: ExportFormat,
  tracks: Track[],
  query: string,
): Promise<{ blob: Blob; filename: string }> {
  const stamp = todayStamp()
  const base = `sonotheque-${stamp}`
  switch (format) {
    case 'pdf':
      return { blob: buildPdf(tracks, query), filename: `${base}.pdf` }
    case 'csv':
      return { blob: new Blob([buildCsv(tracks)], { type: MIME.csv }), filename: `${base}.csv` }
    case 'xlsx':
      return { blob: await buildXlsx(tracks), filename: `${base}.xlsx` }
    case 'json':
      return {
        blob: new Blob([buildJson(tracks, query)], { type: MIME.json }),
        filename: `${base}.json`,
      }
    case 'txt':
      return {
        blob: new Blob([buildTxt(tracks, query)], { type: MIME.txt }),
        filename: `${base}.txt`,
      }
  }
}

export function downloadBlob(blob: Blob, filename: string) {
  const url = URL.createObjectURL(blob)
  const link = document.createElement('a')
  link.href = url
  link.download = filename
  document.body.appendChild(link)
  link.click()
  link.remove()
  setTimeout(() => URL.revokeObjectURL(url), 4000)
}

/** Partage natif si possible, sinon téléchargement. */
export async function shareOrDownload(blob: Blob, filename: string): Promise<'shared' | 'downloaded'> {
  const file = new File([blob], filename, { type: blob.type })
  const nav = navigator as Navigator & {
    canShare?: (data?: ShareData) => boolean
    share?: (data: ShareData) => Promise<void>
  }
  if (nav.canShare?.({ files: [file] }) && nav.share) {
    try {
      await nav.share({ files: [file], title: 'Sonothèque' })
      return 'shared'
    } catch (err) {
      if ((err as DOMException)?.name === 'AbortError') throw err
    }
  }
  downloadBlob(blob, filename)
  return 'downloaded'
}
