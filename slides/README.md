# Lire le livre en format slides

Ce dossier permet de transformer les chapitres Markdown du livre en slides.

## Option recommandee: Marp

Prerequis:
- Node.js installe
- Marp CLI installe: `npm i -g @marp-team/marp-cli`

Script fourni:
- `scripts/build-slides.ps1`

## Commandes

Depuis la racine du projet:

```powershell
# 1) Generer uniquement les fichiers slides markdown
./scripts/build-slides.ps1 -SkipRender

# 2) Generer des slides HTML
./scripts/build-slides.ps1 -Format html

# 3) Generer des slides PDF
./scripts/build-slides.ps1 -Format pdf

# 4) Generer des slides PowerPoint
./scripts/build-slides.ps1 -Format pptx

# 5) Option: decouper aussi les sections ### (chapitres denses)
./scripts/build-slides.ps1 -Format html -SplitH3
```

## Resultat

Les fichiers sont crees dans:
- `slides/generated/*.slides.md`
- `slides/generated/*.html` ou `*.pdf` ou `*.pptx`
- `slides/generated/index.html` (page d'index de navigation)
- `slides/generated/All-Chapters.html` (tout le livre dans une seule presentation)

## Lire les slides facilement

1. Genere en HTML:

```powershell
./scripts/build-slides.ps1 -Format html
```

2. Ouvre ensuite `slides/generated/index.html` dans ton navigateur.
3. Clique un chapitre pour ouvrir la presentation.
4. Dans la presentation HTML, utilise les fleches clavier gauche/droite.
5. Pour lire le livre entier sans s'arreter a la fin d'un chapitre: ouvre `slides/generated/All-Chapters.html`.

## Comment fonctionne la conversion

- Le `# Titre` reste la slide d'ouverture.
- Chaque section `##` devient une nouvelle slide.
- Le contenu du chapitre est conserve (texte, code, schemas ASCII).

## Astuce

Commence par:

```powershell
./scripts/build-slides.ps1 -SkipRender
```

Puis ouvre un fichier `*.slides.md` pour verifier la decoupe avant export.
