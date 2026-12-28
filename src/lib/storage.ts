import type { Track } from './types'

/**
 * Persistance locale des métadonnées (IndexedDB, repli localStorage).
 * Seules les métadonnées sont enregistrées : jamais les fichiers audio.
 */

const DB_NAME = 'sonotheque'
const DB_VERSION = 1
const STORE = 'tracks'
const LS_KEY = 'sonotheque:tracks'

let dbPromise: Promise<IDBDatabase> | null = null

function openDb(): Promise<IDBDatabase> {
  if (dbPromise) return dbPromise
  dbPromise = new Promise((resolve, reject) => {
    if (typeof indexedDB === 'undefined') {
      reject(new Error('IndexedDB indisponible'))
      return
    }
    const request = indexedDB.open(DB_NAME, DB_VERSION)
    request.onupgradeneeded = () => {
      const db = request.result
      if (!db.objectStoreNames.contains(STORE)) {
        const store = db.createObjectStore(STORE, { keyPath: 'id' })
        store.createIndex('addedAt', 'addedAt')
      }
    }
    request.onsuccess = () => resolve(request.result)
    request.onerror = () => reject(request.error ?? new Error('Ouverture IndexedDB impossible'))
  })
  return dbPromise
}

function lsRead(): Track[] {
  try {
    const raw = localStorage.getItem(LS_KEY)
    return raw ? (JSON.parse(raw) as Track[]) : []
  } catch {
    return []
  }
}

function lsWrite(tracks: Track[]) {
  try {
    localStorage.setItem(LS_KEY, JSON.stringify(tracks))
  } catch {
    /* quota dépassé : on ignore silencieusement */
  }
}

export async function loadTracks(): Promise<Track[]> {
  try {
    const db = await openDb()
    return await new Promise<Track[]>((resolve, reject) => {
      const tx = db.transaction(STORE, 'readonly')
      const req = tx.objectStore(STORE).getAll()
      req.onsuccess = () => {
        const tracks = (req.result as Track[]) ?? []
        resolve(tracks.sort((a, b) => b.addedAt - a.addedAt))
      }
      req.onerror = () => reject(req.error)
    })
  } catch {
    return lsRead().sort((a, b) => b.addedAt - a.addedAt)
  }
}

export async function saveTracks(tracks: Track[]): Promise<void> {
  if (!tracks.length) return
  try {
    const db = await openDb()
    await new Promise<void>((resolve, reject) => {
      const tx = db.transaction(STORE, 'readwrite')
      const store = tx.objectStore(STORE)
      for (const track of tracks) store.put(track)
      tx.oncomplete = () => resolve()
      tx.onerror = () => reject(tx.error)
      tx.onabort = () => reject(tx.error)
    })
  } catch {
    const existing = lsRead()
    const map = new Map(existing.map((t) => [t.id, t]))
    for (const t of tracks) map.set(t.id, t)
    lsWrite([...map.values()])
  }
}

export async function removeTrack(id: string): Promise<void> {
  try {
    const db = await openDb()
    await new Promise<void>((resolve, reject) => {
      const tx = db.transaction(STORE, 'readwrite')
      tx.objectStore(STORE).delete(id)
      tx.oncomplete = () => resolve()
      tx.onerror = () => reject(tx.error)
    })
  } catch {
    lsWrite(lsRead().filter((t) => t.id !== id))
  }
}

export async function clearTracks(): Promise<void> {
  try {
    const db = await openDb()
    await new Promise<void>((resolve, reject) => {
      const tx = db.transaction(STORE, 'readwrite')
      tx.objectStore(STORE).clear()
      tx.oncomplete = () => resolve()
      tx.onerror = () => reject(tx.error)
    })
  } catch {
    lsWrite([])
  }
}
