# 🎵 Sonothèque

> Ce dépôt contient **deux versions** de Sonothèque :
>
> | Version | Emplacement | Techno |
> | --- | --- | --- |
> | 🌐 Web / PWA | racine du dépôt | React 19 + TypeScript + Vite |
> | 📱 Mobile native | [`mobile/`](./mobile) | Flutter (Android + iOS) |
>
> La version mobile **scanne toute seule** la bibliothèque musicale du téléphone (aucune
> sélection fichier par fichier) et **ignore les sons de moins de 1 min 30**.
>
> **📲 Installer l'application Android :**
> **Actions** → dernière exécution *« Flutter — APK & AAB »* → **Artifacts** → `sonotheque-apk`
> → décompresser → installer `app-release.apk` sur le téléphone.
>
> Détails, build local et publication sur les stores : [`mobile/README.md`](./mobile/README.md).

**Scannez vos fichiers musicaux, explorez leurs métadonnées et partagez-les.**

Sonothèque est une application web mobile (installable, fonctionne hors-ligne) qui lit les
métadonnées *telles quelles* de vos fichiers audio — tags communs **et balises brutes** — puis
vous permet de les rechercher et de les exporter en **PDF, CSV, Excel, JSON ou TXT**.

Aucun fichier n'est envoyé sur un serveur : l'analyse se fait dans le navigateur et seules les
métadonnées sont conservées sur l'appareil (IndexedDB).

---

## ✨ Fonctionnalités

- **Analyse de fichiers audio** : MP3, FLAC, M4A/AAC, WAV, OGG, OPUS, AIFF, WMA, APE, DSF…
- **Métadonnées complètes** : titre, artiste, artiste album, album, piste/disque, année, genre,
  compositeur, label, ISRC, BPM, commentaire, durée, débit, échantillonnage, canaux, codec,
  conteneur, sans perte…
- **Balises brutes « tel quel »** : chaque tag natif (ID3v2, Vorbis, MP4…) est conservé et affiché.
- **Pochettes** : extraction et miniature automatique de l'image de couverture.
- **Recherche instantanée** sur tous les champs (titre, artiste, album, genre, année, fichier…).
- **Statistiques** : nombre de pistes, durée totale, taille totale.
- **Exports** :
  | Format | Contenu |
  | --- | --- |
  | PDF | Tableau mis en page, prêt à imprimer / envoyer |
  | CSV | Tableau universel (séparateur `;`, accents préservés) |
  | Excel (.xlsx) | 2 feuilles : bibliothèque + tags bruts |
  | JSON | Toutes les métadonnées, champ par champ |
  | TXT | Une fiche lisible par piste |
- **Partage natif** : utilise la feuille de partage du téléphone (WhatsApp, e-mail, AirDrop…)
  quand elle est disponible, sinon télécharge le fichier.
- **Hors-ligne / installable** : PWA avec manifeste et service worker.

## 🚀 Démarrer

```bash
npm install
npm run dev      # http://localhost:5173
npm run build    # build de production dans dist/
npm run preview  # prévisualiser le build
```

Sur téléphone, ouvrez l'URL de prévisualisation puis « Ajouter à l'écran d'accueil » pour
l'utiliser comme une application.

## 🧱 Stack technique

- **React 19 + TypeScript + Vite**
- [`music-metadata`](https://github.com/Borewit/music-metadata) pour la lecture des tags
  (avec repli sur les premiers mégaoctets du fichier et sur un élément `<audio>` pour la durée)
- **jsPDF + jsPDF-AutoTable** pour le PDF
- **SheetJS (xlsx)** pour le classeur Excel
- **IndexedDB** (repli `localStorage`) pour la persistance locale

```
src/
├── App.tsx               # écran principal, import, recherche, exports
├── components/           # TrackRow, DetailSheet, ExportSheet, Sheet, Icons
├── lib/
│   ├── parse.ts          # lecture d'un fichier audio → Track
│   ├── storage.ts        # persistance locale
│   ├── exporters.ts      # PDF / CSV / XLSX / JSON / TXT + partage
│   ├── format.ts         # formatage (durée, octets, formats…)
│   └── types.ts
└── styles.css
```

## 🔒 Confidentialité

Les fichiers audio ne quittent jamais l'appareil : ils sont lus localement, puis seules leurs
métadonnées sont enregistrées. « Vider » la bibliothèque n'efface aucun fichier musical.

## 📌 Limites connues

- L'analyse dépend des tags présents dans les fichiers : un fichier sans tag est affiché avec
  son nom de fichier comme titre.
- Les très gros fichiers sont lus en flux ; sur d'anciens navigateurs, seule la partie
  contenant les tags est analysée (la durée est alors obtenue autrement).
