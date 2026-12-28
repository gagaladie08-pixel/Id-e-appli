/** Modèle de données : tout ce qu'on sait d'une piste, "tel quel". */

export interface RawTag {
  /** Identifiant natif de la balise (ex: TIT2, ©ART, ALBUM…) */
  id: string
  value: string
}

export interface Track {
  id: string
  // Fichier
  fileName: string
  fileSize: number
  fileType: string
  // Tags communs
  title: string
  artist: string
  albumArtist: string
  album: string
  trackNo: string
  discNo: string
  year: string
  genre: string
  composer: string
  comment: string
  isrc: string
  label: string
  bpm: string
  // Format audio
  duration: number // secondes
  bitrate: number // bps
  sampleRate: number // Hz
  channels: number
  codec: string
  container: string
  lossless: boolean
  // Divers
  cover?: string // data URL (miniature)
  rawTags: RawTag[]
  addedAt: number
}

export type ExportFormat = 'pdf' | 'csv' | 'xlsx' | 'json' | 'txt'

export interface ExportScope {
  tracks: Track[]
  query: string
}
