# Sillage backup

*English version: [see below](#english-version).*

Le sillage, c'est la trace qu'un bateau laisse derrière lui. Sillage backup garde celle de tes dossiers : une copie fidèle sur un disque chiffré, mise à jour à chaque passage, où rien de ce qui disparaît n'est effacé avant la sauvegarde suivante.

Trois scripts pour sauvegarder plusieurs dossiers vers un disque dur externe chiffré : un pour macOS, un pour Linux et un pour Windows. Ils fonctionnent de la même façon et ne demandent presque rien à installer.

Chaque script compare chaque dossier à sa sauvegarde, montre précisément ce qui va changer, attend ton accord, puis ne copie que ce qui a changé. Les fichiers supprimés ou remplacés ne disparaissent pas tout de suite : ils sont mis de côté sur le disque jusqu'à la sauvegarde suivante.

Les scripts gèrent aussi le cas d'un dossier cloud synchronisé et d'un coffre Cryptomator déverrouillé, mais ils s'adaptent à n'importe quels dossiers en modifiant quelques lignes.

Un quatrième script, pour macOS, copie ensuite ce disque de sauvegarde vers un second disque, pour garder une copie de secours (copie N-1). Il vérifie que la copie se fait dans le bon sens : un disque plus ancien ne peut jamais écraser le plus récent. Voir [Copie d'un disque vers un autre](#copie-dun-disque-vers-un-autre-macos).

**Version actuelle : 1.0.9** ([historique des versions](#historique-des-versions)).

![Exemple de rapport HTML affiché avant la sauvegarde](Exemple%20de%20rapport.png)

*Exemple de rapport : un dossier de photos renommé est déplacé sur le disque sans être recopié.*

## Choisir la version

| Système | Fichier | Langage | À installer |
|---|---|---|---|
| macOS | [`macOS/sauvegarde-universal-macOS.sh`](macOS/sauvegarde-universal-macOS.sh) | zsh | rien |
| Linux | [`Linux/sauvegarde-universal-Linux.sh`](Linux/sauvegarde-universal-Linux.sh) | zsh | zsh, s'il n'est pas déjà là |
| Windows 10 ou 11 | [`Windows/sauvegarde-universal-Windows.ps1`](Windows/sauvegarde-universal-Windows.ps1) | PowerShell 5.1 ou 7 | rien (PowerShell 5.1 est fourni avec Windows) |
| macOS, copie d'un disque vers un autre | [`macOS/copie-disque-a-disque-macOS.sh`](macOS/copie-disque-a-disque-macOS.sh) | zsh | rien |

Chaque système a son dossier dans le dépôt : `macOS`, `Linux` et `Windows`. Pour la sauvegarde, tu n'as besoin que du fichier de ton système. Le fonctionnement, les confirmations, le rapport et la corbeille sont les mêmes partout. Le script de copie de disque est facultatif.

## Ce qu'ils font

- **Trois confirmations avant toute modification** : les emplacements, le coffre Cryptomator, puis le détail des changements.
- **Une analyse claire** : un résumé dans le terminal et un rapport HTML ouvert dans le navigateur, avec graphiques, dossiers les plus touchés, déplacements (avant → après) et listes détaillées.
- **Une lecture plus rapide** : sous macOS et Linux, la source et la sauvegarde sont lues en même temps. Pendant l'analyse, une ligne indique le nombre de fichiers lus et le temps écoulé.
- **Une copie incrémentale** : seuls les fichiers nouveaux ou modifiés sont copiés.
- **La détection des déplacements et des renommages** : un dossier réorganisé est déplacé sur le disque, pas recopié. Réorganiser 100 Go de photos prend quelques secondes au lieu de plusieurs heures.
- **Une corbeille de sauvegarde** : les fichiers supprimés et les anciennes versions des fichiers modifiés sont rangés dans un dossier à la racine du disque. Il est vidé au début de la sauvegarde suivante.
- **Une barre de progression sur trois lignes** : pourcentage, volume copié et vitesse en temps réel ; puis volume, nombre de fichiers et temps restants ; puis le chemin du fichier en cours, sur toute la largeur de la fenêtre.
- **Le temps de chaque étape** : analyse, vidage de la corbeille, suppressions et déplacements, copie et vérification, puis la durée totale. Le temps passé à répondre aux questions n'est pas compté.
- **La sauvegarde de l'iPhone en option** : à la fin, le script propose de copier la sauvegarde locale de l'iPhone, après avoir comparé sa date et sa taille avec celle du disque.
- **La reprise après une interruption** : Ctrl + C, disque débranché, ordinateur éteint… il suffit de relancer le script. Il ne recopie que ce qui manque, et ne vide pas la corbeille tant que la sauvegarde interrompue n'est pas terminée.
- **Une vérification finale** : chaque dossier est recomparé à sa source après la copie, avec le nombre de fichiers, et une barre d'avancement comme pour la copie.
- **Aucun fichier système** : `.DS_Store`, `Thumbs.db`, `desktop.ini`, index Spotlight, corbeilles des disques, fichiers de verrouillage Office ou LibreOffice, téléchargements incomplets…

## Prérequis

### macOS

- macOS, avec le shell zsh (par défaut depuis macOS Catalina).
- Un disque de sauvegarde monté dans `/Volumes`, de préférence chiffré (APFS chiffré). Le script vérifie le chiffrement avec `diskutil` et te prévient s'il n'est pas confirmé.

### Linux

- zsh : `sudo apt install zsh` (Debian, Ubuntu), `sudo dnf install zsh` (Fedora), `sudo pacman -S zsh` (Arch).
- Les outils de base, présents sur toutes les distributions courantes : GNU coreutils, findutils, util-linux (`mountpoint`, `findmnt`, `lsblk`).
- Un disque de sauvegarde monté, de préférence chiffré avec LUKS. Le script vérifie le chiffrement avec `lsblk` et te prévient s'il n'est pas détecté.
- Facultatif : `xdg-open` pour ouvrir le rapport dans le navigateur, et `systemd-inhibit` pour empêcher la mise en veille.

### Windows

- Windows 10 ou 11, avec PowerShell 5.1 (fourni avec Windows) ou PowerShell 7. Microsoft a annoncé que PowerShell 5.1 ne serait plus installé par défaut après Windows 11 26H2 : le script fonctionne aussi avec PowerShell 7, qui est le choix à privilégier.
- Si Smart App Control ou une stratégie d'entreprise impose le mode restreint de PowerShell aux scripts non signés, le script ne peut pas fonctionner. Il le détecte et s'arrête sans rien modifier.
- Un disque de sauvegarde branché, avec une lettre de lecteur (`E:\`, par exemple), de préférence chiffré avec BitLocker. Le script vérifie BitLocker et te prévient s'il n'est pas confirmé.
- Le disque doit être formaté en NTFS ou exFAT. Évite FAT32 : il limite les fichiers à 4 Go et décale les dates au changement d'heure, ce qui ferait tout recopier deux fois par an.

## Installation

1. Télécharge le fichier de ton système, dans son dossier du dépôt (`macOS`, `Linux` ou `Windows`), et range-le où tu veux, par exemple dans ton dossier personnel.
2. Ouvre-le avec un éditeur de texte brut : VS Code, BBEdit, Bloc-notes, gedit… Sous macOS, évite TextEdit : il peut remplacer les guillemets droits `"` par des guillemets typographiques, et le script ne fonctionnerait plus.
3. Adapte la partie **CONFIGURATION**, en haut du fichier, en suivant la section [Configuration](#configuration) ci-dessous.
4. Lance le script (voir [Utilisation](#utilisation)). Rien n'est modifié avant que tu tapes `oui` : un premier lancement permet donc de vérifier la configuration sans risque.

Au premier lancement :

- **macOS** : macOS demandera peut-être que Terminal accède à tes Documents ou à un volume amovible. Accepte.
- **Windows** : garde le fichier en UTF-8 avec BOM, son encodage d'origine. Le Bloc-notes et VS Code le conservent. Sinon, les accents s'afficheraient mal dans PowerShell 5.1.

## Configuration

Tout se règle dans la partie **CONFIGURATION**, en haut du script. Seules deux choses sont obligatoires : le disque de sauvegarde (étape 1) et les dossiers à sauvegarder (étape 2). Les lignes concernées sont marquées « À MODIFIER ». Tout le reste peut garder ses valeurs par défaut.

### Étape 1 : le disque de sauvegarde

Remplace `NOM_DU_DISQUE` (ou `X:\` sous Windows) par ton disque :

| Système | Ligne à modifier | Comment trouver la bonne valeur |
|---|---|---|
| macOS | `DISQUE="/Volumes/NOM_DU_DISQUE"` | Le nom du disque tel qu'il apparaît dans le Finder, ou la commande `ls /Volumes` |
| Linux | `DISQUE="/media/$USER/NOM_DU_DISQUE"` | La commande `findmnt -l` ou `lsblk -f`. Un disque USB est en général monté dans `/media/$USER/NOM` (Debian, Ubuntu) ou `/run/media/$USER/NOM` (Fedora, Arch) |
| Windows | `$DISQUE = "X:\"` | La lettre du disque dans l'Explorateur, « Ce PC » (par exemple `E:\`). Un dossier de ce disque est aussi possible : `E:\Sauvegardes` |

La corbeille de sauvegarde est créée dans ce dossier.

### Étape 2 : les dossiers à sauvegarder

Les dossiers sont décrits par **quatre listes qui se lisent en colonnes** : la 1re valeur de chaque liste décrit le 1er dossier, la 2e valeur le 2e dossier, et ainsi de suite.

| Liste | Rôle | Exemple |
|---|---|---|
| `NOMS` | Nom court affiché dans le résumé. Un simple nom, sans `/`, `\` ni `:`. Il sert aussi de sous-dossier dans la corbeille | `"Documents"` |
| `SOURCES` | Dossier à sauvegarder, en chemin complet. `$HOME` (macOS, Linux) ou `$env:USERPROFILE` (Windows) désigne ton dossier personnel | `"$HOME/Documents"` |
| `DESTINATIONS` | Dossier de sauvegarde, **relatif au disque** : `"Documents"` donne `/Volumes/NOM_DU_DISQUE/Documents`. Il est créé s'il n'existe pas | `"Documents"` |
| `EXCLUSIONS` | Sous-dossiers de la source à ignorer, relatifs à la source, séparés par `;`. `""` = rien à exclure | `"Machines virtuelles"` |

Pour trouver le chemin complet d'un dossier :

- **macOS** : glisse le dossier dans une fenêtre Terminal, son chemin s'affiche ;
- **Linux** : dans le gestionnaire de fichiers, Ctrl + L affiche le chemin du dossier ouvert ;
- **Windows** : dans l'Explorateur, clic droit sur le dossier > « Copier en tant que chemin d'accès » (le chemin est copié avec ses guillemets).

Configuration par défaut : seul le dossier Documents est sauvegardé.

```zsh
# macOS et Linux : valeurs séparées par des espaces
NOMS=(          "Documents" )
SOURCES=(       "$HOME/Documents" )
DESTINATIONS=(  "Documents" )
EXCLUSIONS=(    "" )
```

```powershell
# Windows : valeurs séparées par des virgules
$NOMS =         @( "Documents" )
$SOURCES =      @( "$env:USERPROFILE\Documents" )
$DESTINATIONS = @( "Documents" )
$EXCLUSIONS =   @( "" )
```

#### Ajouter un dossier

Ajoute une valeur **à la fin de chacune des quatre listes**, même s'il n'y a rien à exclure (mets alors `""` dans `EXCLUSIONS`). Exemple : ajouter le dossier Images.

```zsh
# macOS et Linux
NOMS=(          "Documents"         "Images" )
SOURCES=(       "$HOME/Documents"   "$HOME/Pictures" )
DESTINATIONS=(  "Documents"         "Images" )
EXCLUSIONS=(    ""                  "" )
```

```powershell
# Windows : n'oublie pas la virgule entre deux valeurs
$NOMS =         @( "Documents",                   "Images" )
$SOURCES =      @( "$env:USERPROFILE\Documents",  "$env:USERPROFILE\Pictures" )
$DESTINATIONS = @( "Documents",                   "Images" )
$EXCLUSIONS =   @( "",                            "" )
```

Les espaces qui alignent les colonnes sont facultatifs : ils servent seulement à la lisibilité.

#### Retirer un dossier

Supprime sa valeur **dans chacune des quatre listes**, à la même position. Sa sauvegarde déjà présente sur le disque n'est ni mise à jour ni effacée : supprime-la toi-même si tu n'en veux plus.

#### Changer un emplacement

Modifie la valeur dans `SOURCES` (le dossier d'origine) ou dans `DESTINATIONS` (le dossier sur le disque). Si tu changes une destination, la sauvegarde suivante recopie tout dans le nouveau dossier. L'ancien reste sur le disque : supprime-le toi-même ou renomme-le avant, sur le disque, pour éviter la recopie.

Pour un changement ponctuel, sans modifier le script, réponds `n` à la confirmation 1 : le script te propose alors chaque emplacement l'un après l'autre, pour cette fois seulement.

#### Exclure des sous-dossiers

Indique leur chemin relatif à la source, séparés par `;` : `"Machines virtuelles;Téléchargements/Anciens"`. Sous Windows, `/` et `\` sont acceptés. Un dossier exclu n'est ni copié ni supprimé sur le disque.

#### Règles vérifiées au démarrage

Si l'une de ces règles n'est pas respectée, le script s'arrête avec un message clair avant de toucher à quoi que ce soit :

- les quatre listes ont le même nombre de valeurs ;
- chaque source est un chemin complet, et aucune ne se trouve sur le disque de sauvegarde ;
- chaque destination est relative au disque et ne contient pas `..` ;
- deux destinations ne sont jamais l'une dans l'autre (`Cloud` et `Cloud/Coffre`, par exemple), et aucune ne chevauche la corbeille.

### Étape 3 (facultatif) : un coffre Cryptomator

Si l'un des dossiers est un coffre Cryptomator déverrouillé, indique son nom (celui de `NOMS`) dans `COFFRE`. Le script vérifiera qu'il est bien déverrouillé avant chaque sauvegarde (confirmation 2). Laisse `COFFRE=""` s'il n'y en a pas.

Sa source est le point de montage du coffre déverrouillé :

- **macOS** : `/Volumes/NOM_DU_COFFRE` ;
- **Windows** : la lettre de lecteur donnée par Cryptomator, par exemple `Z:\` ;
- **Linux** : le point de montage indiqué dans Cryptomator, dans les options du coffre.

Si le dossier chiffré du coffre est rangé dans un dossier que tu sauvegardes aussi (un dossier cloud, par exemple), exclus-le de ce dossier : son contenu est déjà sauvegardé, déchiffré, par le coffre monté. Exemple complet avec Documents, un dossier cloud et un coffre :

```zsh
# macOS (sous Linux, seuls DISQUE et la source du coffre changent)
DISQUE="/Volumes/Disque Sauvegarde"
NOMS=(          "Documents"            "Cloud"                       "Coffre" )
SOURCES=(       "$HOME/Documents"      "$HOME/CHEMIN/DOSSIER_CLOUD"  "/Volumes/NOM_DU_COFFRE" )
DESTINATIONS=(  "Documents"            "Cloud/Fichiers"              "Cloud/Coffre" )
EXCLUSIONS=(    "Machines virtuelles"  "DOSSIER_CHIFFRE_DU_COFFRE"   "" )
COFFRE="Coffre"
```

```powershell
# Windows
$DISQUE = "E:\"
$NOMS =         @( "Documents",                   "Cloud",                          "Coffre" )
$SOURCES =      @( "$env:USERPROFILE\Documents",  "$env:USERPROFILE\DOSSIER_CLOUD", "Z:\" )
$DESTINATIONS = @( "Documents",                   "Cloud\Fichiers",                 "Cloud\Coffre" )
$EXCLUSIONS =   @( "Machines virtuelles",         "DOSSIER_CHIFFRE_DU_COFFRE",      "" )
$COFFRE = "Coffre"
```

### Étape 4 (facultatif) : la sauvegarde iPhone

À la fin de chaque sauvegarde, le script propose de copier la sauvegarde locale de l'iPhone (voir [Sauvegarde iPhone](#4-sauvegarde-iphone-facultative)).

| Réglage | Rôle |
|---|---|
| `IPHONE_SOURCE` | Dossier qui contient les sauvegardes iPhone. Mets `""` pour ne jamais proposer cette étape |
| `IPHONE_DESTINATION` | Dossier de destination, relatif au disque (par défaut `Sauvegarde iPhone`) |

Valeur par défaut de `IPHONE_SOURCE` :

- **macOS** : `$HOME/Library/Application Support/MobileSync/Backup`, l'emplacement standard. Rien à changer.
- **Windows** : `$env:USERPROFILE\Apple\MobileSync\Backup`, l'emplacement standard. Si ce dossier n'existe pas, le script essaie celui d'iTunes téléchargé sur le site d'Apple. Rien à changer.
- **Linux** : `""`, l'étape est désactivée. Pour l'activer, indique le dossier utilisé avec `idevicebackup2 backup DOSSIER`.

### Autres réglages (facultatifs)

| Réglage | Rôle |
|---|---|
| `CORBEILLE_NOM` | Nom du dossier qui reçoit les fichiers retirés, à la racine du disque. Un simple nom |
| `SEUIL_ALERTE` | Pourcentage de fichiers retirés d'une destination au-delà duquel une alerte s'affiche (30 par défaut) |
| `FICHIERS_IGNORES` | Fichiers techniques jamais sauvegardés, un motif par ligne (`*` = n'importe quoi). Pour en ajouter un, ajoute une ligne, par exemple `'*.tmp'` |
| `DOSSIERS_IGNORES` | Dossiers système jamais parcourus, où qu'ils soient |

## Utilisation

**macOS et Linux**, dans le terminal, depuis le dossier du script :

```zsh
zsh sauvegarde-universal-macOS.sh
zsh sauvegarde-universal-Linux.sh
```

Ou, après un `chmod +x` sur le fichier : `./sauvegarde-universal-macOS.sh`.

**Windows**, dans PowerShell, depuis le dossier du script :

```powershell
powershell -ExecutionPolicy Bypass -File .\sauvegarde-universal-Windows.ps1
```

`-ExecutionPolicy Bypass` autorise ce script pour ce lancement seulement, sans changer le réglage de Windows. Avec PowerShell 7, remplace `powershell` par `pwsh`.

### 1. Emplacements

Le script affiche le disque (et s'il est chiffré), chaque source avec sa destination et ses exclusions, et l'emplacement de la corbeille.

Si tu réponds `n`, il te demande chaque emplacement l'un après l'autre. Glisse un dossier dans la fenêtre ou tape son chemin, ou appuie sur Entrée pour garder la valeur actuelle. Ces changements ne valent que pour cette fois : pour les rendre permanents, modifie la configuration.

### 2. Coffre Cryptomator

Le script vérifie que le coffre est bien déverrouillé (accessible et non vide), puis te demande de confirmer. S'il est verrouillé, déverrouille-le dans Cryptomator et appuie sur Entrée, ou tape `i` pour faire la sauvegarde sans lui. Sa sauvegarde existante n'est alors pas touchée.

### 3. Analyse et lancement

Le script compare chaque source à sa sauvegarde, puis affiche :

- dans le terminal, un résumé par dossier : nouveaux, modifiés, déplacés, supprimés, inchangés, dossiers les plus touchés ;
- dans le navigateur, un rapport détaillé avec graphiques et listes. C'est un fichier temporaire, supprimé à la fin du script. Sous Linux sans affichage graphique, le script indique seulement son emplacement.

Il indique aussi la place disponible et, s'il y en a une, la taille de la corbeille qui va être vidée. Tape `oui` pour lancer la sauvegarde. Toute autre réponse annule sans rien modifier.

### 4. Sauvegarde iPhone (facultative)

À la fin, que la sauvegarde des dossiers ait eu lieu, ait été annulée ou n'ait rien eu à faire, le script demande s'il faut aussi copier la sauvegarde iPhone. Pour chaque appareil trouvé dans `IPHONE_SOURCE`, il affiche :

- la date et la taille de la sauvegarde sur l'ordinateur, et si elle est chiffrée ;
- la date et la taille de la sauvegarde du même nom sur le disque, s'il y en a une ;
- laquelle est la plus récente.

Puis il te demande ce que tu veux faire :

- **aucune sauvegarde sur le disque** : copie complète ;
- **une sauvegarde plus ancienne sur le disque** : elle est mise dans la corbeille de sauvegarde, le script vérifie qu'elle y est bien, puis copie celle de l'ordinateur ;
- **une sauvegarde identique ou plus récente sur le disque** : le script te le signale et te demande si tu veux la remplacer quand même.

La copie se fait d'abord sous un nom temporaire caché. Elle n'est renommée qu'une fois le nombre de fichiers et le volume vérifiés, pour qu'une copie interrompue ne passe jamais pour une sauvegarde complète. Si la place manque pour garder l'ancienne sauvegarde dans la corbeille, le script propose de la supprimer définitivement à la place, avec une confirmation séparée. Pendant la copie, ne lance pas de nouvelle sauvegarde de l'iPhone.

Où se trouve la sauvegarde de l'iPhone :

- **macOS** : sauvegarde faite par le Finder, dans `~/Library/Application Support/MobileSync/Backup`. macOS protège ce dossier : pour que le script puisse le lire, autorise Terminal dans **Réglages Système > Confidentialité et sécurité > Accès complet au disque**.
- **Windows** : sauvegarde faite par l'app Appareils Apple ou par iTunes, dans `%USERPROFILE%\Apple\MobileSync\Backup`. Si ce dossier n'existe pas, le script essaie celui d'iTunes téléchargé sur le site d'Apple : `%APPDATA%\Apple Computer\MobileSync\Backup`.
- **Linux** : il n'y a pas d'emplacement standard. Une sauvegarde se fait avec `idevicebackup2 backup DOSSIER` (paquet `libimobiledevice-utils`). Indique ce `DOSSIER` dans `IPHONE_SOURCE` pour activer l'étape.

## Copie d'un disque vers un autre (macOS)

`copie-disque-a-disque-macOS.sh`, dans le dossier `macOS`, rend un second disque identique à ton disque de sauvegarde. Tu disposes ainsi d'une copie de secours (copie N-1), que tu peux ranger ailleurs. Il reprend le fonctionnement des scripts de sauvegarde : analyse, rapport HTML, détection des déplacements, corbeille, barre de progression, reprise après interruption et vérification finale. Le disque d'origine n'est **jamais modifié**.

### Configuration

| Réglage | Rôle |
|---|---|
| `DISQUE_ORIGINE` | Le disque le plus à jour, qui est copié. Par exemple `/Volumes/NOM_DISQUE_ORIGINE`. **À modifier** |
| `DISQUE_COPIE` | Le disque N-1, qui reçoit la copie. Son contenu devient identique à celui de l'origine. **À modifier** |
| `UUID_ORIGINE`, `UUID_COPIE` | Facultatif mais conseillé : l'identifiant de volume de chaque disque. Le script refuse de copier si un disque branché ne correspond pas, même s'il porte le bon nom |
| `EXCLUSIONS` | Dossiers du disque d'origine à ne pas copier, séparés par `;`. Par défaut, la corbeille des scripts de sauvegarde |
| `CORBEILLE_NOM` | Nom de la corbeille sur le disque de copie (par défaut `_Corbeille de la derniere copie`) |
| `SEUIL_ALERTE` | Pourcentage de fichiers retirés de la copie au-delà duquel une alerte s'affiche |

Pour trouver l'identifiant de volume d'un disque branché :

- le script l'affiche à la confirmation 1 ;
- dans Terminal : `diskutil info "/Volumes/NOM_DU_DISQUE" | grep "Volume UUID"` ;
- dans Utilitaire de disque : sélectionne le volume, puis Fichier > Lire les informations, ligne « UUID du volume ».

L'identifiant change si le disque est reformaté : mets alors la valeur à jour.

### Utilisation

```zsh
zsh copie-disque-a-disque-macOS.sh
```

1. **Confirmation 1, les disques** : le script affiche l'origine et la copie, leur identifiant, leur chiffrement et le sens de la copie (`Origine → Copie`), puis te demande de le confirmer.
2. **Vérification 2, le sens de la copie** : le script compare les dates des deux disques et s'arrête si la copie contient quelque chose de plus récent que l'origine (voir ci-dessous).
3. **Confirmation 3, le lancement** : résumé, rapport HTML, puis `oui` pour lancer la copie.

### Vérification du sens de la copie

Avant toute modification, le script vérifie que le disque le plus ancien ne va pas écraser le plus récent :

1. **Les disques** : les deux doivent être branchés et différents. Si les identifiants sont renseignés, ils doivent correspondre.
2. **La carte d'identité** : à chaque copie, le script écrit un petit fichier caché `.sillage-copie` à la racine du disque de copie. Si le disque indiqué comme origine porte ce fichier, les disques sont inversés : le script s'arrête.
3. **Les dates** : si la copie contient un fichier plus récent que l'origine (modifié sur la copie, ou ajouté après la dernière modification de l'origine), le script s'arrête et liste ces fichiers. Rien n'est modifié.

Si un jour tu veux échanger les rôles des deux disques, supprime d'abord le fichier `.sillage-copie` du disque qui devient l'origine.

### Fichier « Dernière sauvegarde »

Après chaque copie, un fichier texte daté est écrit à la racine du disque de copie, par exemple `2026-12-06 - Dernière sauvegarde.txt`. Il indique :

- la date de la copie, les deux disques et le résultat ;
- la liste des fichiers ajoutés, modifiés, déplacés et supprimés, des dossiers créés et retirés, et des éventuelles erreurs.

Il remplace celui de la copie précédente. S'il n'y a rien à copier, il n'est pas modifié : il garde la date de la dernière copie qui a changé quelque chose.

### Messages propres à la copie de disque

| Message | Signification |
|---|---|
| `⛔ Le disque d'origine « … » est lui-même une copie` | Les disques semblent inversés. Vérifie `DISQUE_ORIGINE` et `DISQUE_COPIE`. |
| `⛔ La copie contient … fichier(s) plus récent(s) que l'origine` | La copie a été modifiée après l'origine, ou les disques sont inversés. Récupère ou supprime ces fichiers sur la copie, puis relance. |
| `⛔ … n'est pas le disque d'origine attendu` (ou `de copie`) | L'identifiant du disque branché ne correspond pas à `UUID_ORIGINE` (ou `UUID_COPIE`). |
| `⛔ … sont le même disque` | `DISQUE_ORIGINE` et `DISQUE_COPIE` désignent le même disque. |
| `⚠️ Le disque de copie n'est pas vide et n'a jamais reçu de copie de ce script` | Première copie vers un disque déjà utilisé : ce qui n'existe pas sur l'origine ira dans la corbeille. Tu peux annuler. |
| `⚠️ Le disque de copie a été rempli à partir d'un autre disque` | La copie vient d'un autre disque d'origine. Tu peux annuler. |

### À savoir

- Seules écritures possibles sans `oui` : quand les deux disques sont déjà identiques, le script peut mettre à jour la carte d'identité de la copie et retirer le témoin d'une copie interrompue.
- Le script copie tout le disque, sauf les dossiers système et les exclusions. Il n'est pas conçu pour un disque qui contient des sauvegardes Time Machine.
- Les liens symboliques trouvés sur la copie sont retirés au lancement, comme pour les sauvegardes, et listés dans le fichier « Dernière sauvegarde ».

## Comment les changements sont détectés

Un fichier est considéré comme **modifié** si sa taille ou sa date de modification diffère de celle de la sauvegarde. C'est la méthode de Time Machine et de rsync : rapide, et fiable pour l'usage courant. Le script conserve la date d'origine de chaque fichier copié, pour que la comparaison suivante reste exacte. Sous Windows, les dates sont comparées à 2 secondes près, parce que les disques exFAT arrondissent les dates.

Un fichier est considéré comme **déplacé ou renommé** quand :

1. il a disparu à un endroit de la sauvegarde et est apparu ailleurs dans la source ;
2. il a exactement la même taille et la même date de modification ;
3. son contenu est identique : comparaison complète jusqu'à 2 Mo, sinon comparaison du premier et du dernier mégaoctet.

En cas de doute (plusieurs candidats possibles, ou contenu différent), le fichier est simplement recopié. Un mauvais appariement n'est donc jamais retenu.

Sous macOS, un nom accentué peut être enregistré de deux façons : « é » en un seul caractère, ou « e » suivi d'un accent. macOS les considère comme le même nom, et les scripts macOS aussi : ils comparent les noms sous une forme unique. Un dossier accentué n'est donc jamais vu comme déplacé parce que le disque (HFS+, par exemple) ou un dossier cloud l'enregistre autrement.

### Dossier renommé ou déplacé

Renommer ou déplacer un dossier revient, pour le script, à déplacer tous les fichiers qu'il contient. Ils sont donc reconnus un par un et déplacés sur le disque, sans recopie. Le rapport les regroupe par dossier : `Photos/2025/Vacances → Photos/2025/Vacances Bretagne (14 fichiers)`.

Si tu as aussi changé des choses dans ce dossier :

- les fichiers inchangés sont déplacés ;
- les fichiers ajoutés sont copiés ;
- les fichiers supprimés vont à la corbeille ;
- un fichier modifié apparaît comme « nouveau » à son nouvel emplacement, et son ancienne version comme « supprimée » (dans la corbeille). Le résultat sur le disque est le même que pour une modification classique.

Les dossiers vides sont aussi créés et retirés pour que l'arborescence du disque soit identique à celle de la source.

## La corbeille de sauvegarde

Pendant une sauvegarde, tout ce qui sortirait de la sauvegarde est déplacé dans `_Corbeille de la derniere sauvegarde`, à la racine du disque, en gardant l'arborescence d'origine :

- les fichiers supprimés de la source ;
- l'ancienne version des fichiers modifiés.

Un fichier `_Journal.txt` liste ce qui y a été mis et pourquoi.

Cette corbeille est vidée **au début de la sauvegarde suivante**, après ta confirmation. Si tu remarques une erreur après une sauvegarde, récupère ce qu'il te faut dans la corbeille avant de relancer le script.

Exception : si la sauvegarde précédente a été interrompue, la corbeille n'est **pas** vidée (voir ci-dessous).

## Reprise après une interruption

Une sauvegarde peut s'arrêter à tout moment : Ctrl + C, disque débranché, fenêtre fermée, ordinateur éteint ou mis en veille de force. Pour la terminer, relance simplement le script.

- **Fichiers déjà copiés** : ils sont gardés. Le script recompare les sources au disque et ne copie que ce qui manque. Un fichier à moitié copié n'existe que sous son nom temporaire caché (`.~sauv-…`) : il est supprimé et recopié.
- **Corbeille** : au début d'une sauvegarde, le script pose un témoin caché dans la corbeille (`.en_cours_dossiers`, et `.en_cours_iphone` pour l'étape iPhone). Il ne le retire qu'à la fin. Si un témoin est encore là au lancement suivant, la confirmation 3 l'indique. La corbeille est alors conservée et complétée, au lieu d'être vidée. Rien de ce qui y avait été mis avant l'interruption n'est perdu. Elle sera vidée normalement à la sauvegarde d'après.
- **Place libre** : en cas de reprise, la place occupée par la corbeille n'est pas comptée comme disponible.
- **Sauvegarde iPhone** : la copie partielle reste sur le disque dans un dossier caché. Au lancement suivant, le script affiche « une copie interrompue » et propose de la reprendre. Les fichiers identiques (même taille et même date) ne sont pas recopiés. Les fichiers qui n'existent plus sur l'ordinateur sont retirés. L'ancienne sauvegarde reste dans la corbeille jusqu'à la fin de la copie.

## Sécurité

- Le script n'écrit que dans les dossiers de destination et dans la corbeille, tous sur le disque de sauvegarde. Il ne modifie jamais les sources.
- Rien n'est modifié avant la confirmation 3.
- Les chemins sont vérifiés au démarrage : destinations imbriquées, source située sur le disque, disque situé dans une source, destination et corbeille qui se chevauchent.
- Si une source est vide alors que sa sauvegarde ne l'est pas (un coffre mal monté, par exemple), ce dossier est ignoré pour ne pas vider la sauvegarde.
- Si une sauvegarde retirerait beaucoup de fichiers d'une destination (plus de `SEUIL_ALERTE` %), une alerte s'affiche avant la confirmation.
- La place libre est vérifiée avant la copie.
- Chaque fichier est d'abord copié sous un nom temporaire caché, puis renommé une fois la copie vérifiée. Un fichier à moitié copié ne remplace donc jamais le bon.
- La mise en veille est bloquée pendant la sauvegarde (`caffeinate` sous macOS, `systemd-inhibit` sous Linux, `SetThreadExecutionState` sous Windows).
- **Liens symboliques et jonctions sur le disque de sauvegarde** : un lien sur le disque pourrait faire écrire, déplacer ou supprimer des fichiers en dehors du disque. Si le chemin d'une destination, de la corbeille ou de la sauvegarde iPhone passe par un lien, le script s'arrête. Les liens trouvés à l'intérieur d'une sauvegarde (copiés autrefois par un autre outil, par exemple ceux d'un dossier `node_modules`) sont annoncés à l'analyse, puis retirés au lancement, avant toute autre opération. Seul le lien est retiré, jamais sa cible, et sa cible est notée dans le journal de la corbeille. Le script ne sauvegarde jamais les liens : ils n'ont rien à faire dans une sauvegarde.
- **Suppressions sans suivre les liens** : la corbeille et les anciennes sauvegardes iPhone sont supprimées sans jamais suivre un lien ou une jonction. Sous Windows, le script n'utilise pas `Remove-Item -Recurse`, qui peut suivre une jonction avec PowerShell 5.1.
- **Noms vérifiés** : `NOMS`, `CORBEILLE_NOM` et les destinations ne peuvent contenir ni `..` ni séparateur de dossier là où ce n'est pas prévu. Une erreur de configuration ne peut donc pas faire écrire en dehors du disque ou de la corbeille.
- **Affichage neutralisé** : les caractères de contrôle d'un nom de fichier ou d'appareil sont remplacés par `?` dans le terminal, et tout est échappé dans le rapport HTML. Un nom piégé ne peut ni piloter le terminal ni injecter de code dans le rapport.
- **Outils du système** : sous macOS et Linux, le script utilise en priorité les outils de `/usr/bin` et `/bin`. Des versions GNU installées avec Homebrew, par exemple, ne faussent donc pas les résultats.
- Ctrl + C interrompt proprement. Ce qui a déjà été copié est conservé, et la sauvegarde suivante reprend là où elle s'est arrêtée, sans vider la corbeille (voir Reprise après une interruption).
- Le disque contient une copie **déchiffrée** du coffre Cryptomator : il doit lui-même être chiffré (FileVault ou APFS chiffré sous macOS, LUKS sous Linux, BitLocker sous Windows). Le rapport HTML, qui liste des noms de fichiers, est supprimé à la fin du script. Les fichiers temporaires sont lisibles par toi seul.

Conseils :

- Préfère une sauvegarde iPhone **chiffrée** (option dans le Finder ou l'app Appareils Apple) : une sauvegarde non chiffrée contient tes messages et photos en clair.
- Sous macOS, l'index Spotlight du disque de sauvegarde contient le contenu des fichiers déchiffrés. Il reste sur le disque, donc protégé par son chiffrement. Tu peux le désactiver avec `sudo mdutil -i off "/Volumes/NOM_DU_DISQUE"`.
- Ne lance pas le script en administrateur (`sudo`) : ce n'est pas nécessaire.
- Si la machine est arrêtée brutalement, le dossier temporaire du script, qui contient la liste des noms de fichiers, reste en place jusqu'au nettoyage automatique par le système. Il n'est lisible que par toi.
- Télécharge les scripts depuis le dépôt d'origine et relis la partie CONFIGURATION avant le premier lancement. Sous Windows, `-ExecutionPolicy Bypass` ne vaut que pour ce lancement et ne change pas le réglage de Windows.

## Messages possibles

| Message | Signification |
|---|---|
| `⛔ Disque de sauvegarde non branché ou verrouillé` | Branche et déverrouille le disque, puis Entrée. |
| `⚠️ chiffrement non confirmé` (ou `non détecté`) | Le disque ne semble pas chiffré. Tu peux continuer ou annuler. |
| `⚠️ Coffre « … » non déverrouillé` | Déverrouille-le dans Cryptomator, ou tape `i` pour sauvegarder sans lui. |
| `⛔ … la source est vide alors que la sauvegarde contient …` | Ce dossier est ignoré par sécurité. Vérifie la source. |
| `⚠️ … % des fichiers de la sauvegarde seraient retirés` | Vérifie que la source est complète avant de taper `oui`. |
| `⛔ Espace insuffisant` | Libère de la place sur le disque. |
| `⛔ Impossible de vider la corbeille` | Un fichier a bloqué la suppression, même après 3 essais. La ligne « Reste » indique lequel. Ferme les fenêtres ouvertes sur la corbeille, supprime-la toi-même, puis relance le script. |
| `impossible de retirer …` ou `copie impossible de …` | Le disque a refusé l'opération, même une fois l'élément déverrouillé. La ligne « Détail système » donne la raison. Aucun fichier n'est effacé dans ce cas, et le script réessaie au prochain lancement. |
| `⚠️ … élément(s) illisible(s) ignoré(s)` | Un problème d'autorisations. Sous macOS, vérifie l'accès de Terminal dans Réglages Système > Confidentialité et sécurité. |
| `⚠️ … différence(s) entre la source et la sauvegarde` | Des fichiers ont changé pendant la copie : relance le script. |
| `⛔ Impossible de lire …/MobileSync/Backup` | Dossier absent ou accès refusé. Sous macOS, donne l'« Accès complet au disque » à Terminal. |
| `⛔ Copie incomplète` (iPhone) | La copie partielle reste dans un dossier caché `.~sauv-…`, et l'ancienne sauvegarde dans la corbeille. Relance le script : la copie reprend là où elle s'est arrêtée. |

Code de sortie : `0` réussite ou rien à faire, `1` erreur bloquante, `2` sauvegarde terminée avec des avertissements, `130` interruption (macOS et Linux).

## Limites connues

- Les liens symboliques (et, sous Windows, les jonctions) sont ignorés et signalés. Sous Windows, les dossiers OneDrive ne sont pas concernés : ils sont bien sauvegardés.
- Sous macOS et Linux, les fichiers dont le nom contient un retour à la ligne sont ignorés et signalés. Si un dossier a disparu de la source et que, sur le disque, il ne contient plus que des fichiers de ce genre, il est mis à la corbeille.
- Les dossiers exclus ne sont ni copiés ni supprimés côté disque. Une ancienne sauvegarde d'un dossier exclu reste donc en place tant que tu ne la supprimes pas.
- Une modification qui ne change ni la taille ni la date d'un fichier n'est pas détectée. C'est très rare en pratique.
- La copie est vérifiée par la taille et la date, pas par une empreinte du contenu. Une corruption silencieuse du disque n'est donc pas détectée.
- Un lien symbolique créé sur le disque pendant l'exécution, entre la vérification et la copie, n'est pas détecté. Il faudrait pour cela un accès en écriture au disque pendant la sauvegarde.
- Les fichiers vides (0 octet) ne sont pas reconnus comme déplacés : ils sont recopiés, ce qui est instantané.
- Les dates du rapport utilisent le fuseau horaire actuel : une date d'été peut y apparaître avec une heure de décalage.
- Sous Windows, un changement de nom qui ne touche que les majuscules (`photo.jpg` → `Photo.jpg`) n'est pas reporté sur le disque, puisque Windows considère que c'est le même nom.
- Sous Windows avec PowerShell 5.1, les chemins de plus de 260 caractères peuvent échouer. PowerShell 7 n'a pas cette limite.
- Sous Windows, les fichiers OneDrive « disponibles en ligne uniquement » sont téléchargés pendant la copie.
- La première sauvegarde copie tout et peut être longue sur un disque mécanique. Les suivantes sont beaucoup plus rapides.

## État des tests

Les trois versions ont été testées sur des données d'exemple :

- première sauvegarde, dossier renommé, fichiers modifiés, supprimés et en lecture seule ;
- fichiers et dossiers verrouillés ou protégés contre la suppression (macOS), sur un disque de test qui applique ces protections ;
- noms avec accents, guillemets et caractères spéciaux, liens symboliques ;
- noms accentués enregistrés sous deux formes différentes (macOS), sur un disque de test qui reproduit le comportement d'APFS et de HFS+ ;
- interruption (Ctrl + C et arrêt brutal) puis reprise, sauvegarde iPhone avec reprise ;
- sécurité : liens plantés dans une sauvegarde (vers un dossier extérieur, et liens de type `node_modules/.bin`), dans le chemin d'une destination et dans la corbeille, nom de fichier contenant des séquences d'échappement, nom de dossier invalide.

| Système | Testé avec | Pas testé |
|---|---|---|
| macOS 26 Tahoe, macOS 27 | Environnement qui simule les commandes de macOS | Un vrai Mac sous macOS 27 |
| Ubuntu 26.04 LTS et 26.10 | Vrais outils, vrais points de montage. Outils de base GNU 9.4, uutils 0.8 (Ubuntu 26.04 à sa sortie) et uutils 0.13 (outils Rust, utilisés par Ubuntu 26.10) | Chiffrement LUKS réel (simulé) |
| Windows 11 26H2 | PowerShell 7.4 et 7.7 sous Linux. Analyse de compatibilité PowerShell 5.1 avec PSScriptAnalyzer : aucun problème | Un vrai PC : BitLocker, lettres de lecteur, blocage de la veille, ouverture du rapport, PowerShell 5.1 en exécution |
| Copie de disque (macOS) | Environnement qui simule les commandes de macOS : première copie, changements, disques inversés, fichier plus récent sur la copie, mauvais identifiant, même disque, liens, interruption et reprise, fichier « Dernière sauvegarde ». Le disque d'origine n'est jamais modifié. Testé aussi par l'auteur sur un vrai Mac, avec deux disques | — |

Les retours sur un vrai Mac ou un vrai PC Windows sont les bienvenus.

## Historique des versions

| Version | Changements |
|---|---|
| 1.0.9 | Un élément verrouillé ou protégé sur le disque (« Verrouillé » dans le Finder, suppression interdite, dossier en lecture seule) est déverrouillé, puis déplacé ou mis à la corbeille, au lieu de provoquer l'erreur « impossible de retirer ». Un fichier verrouillé dans la source est maintenant copié. Scripts macOS et Linux |
| 1.0.8 | Analyse : pendant la lecture, une ligne indique le nombre de fichiers lus et le temps écoulé. Les scripts macOS et Linux lisent la source et la sauvegarde (ou les deux disques) en même temps, à l'analyse comme à la vérification : sur deux disques différents, la lecture prend le temps du plus lent au lieu de la somme des deux |
| 1.0.7 | Un dossier qui n'existe plus dans la source, mais qui contient encore sur le disque des fichiers ignorés par le script (nom avec retour à la ligne, fichier système), est mis à la corbeille au lieu de provoquer l'erreur « dossier non vide conservé » à chaque passage. Scripts macOS et Linux |
| 1.0.6 | Le temps de chaque étape s'affiche (analyse, vidage de la corbeille, suppressions et déplacements, copie, vérification), ainsi que la durée totale, au format « 1 h 02 min 05 s ». La barre de progression passe sur trois lignes, avec un temps restant mieux estimé quand il reste beaucoup de petits fichiers. La vérification finale a aussi sa barre d'avancement. Les déplacements du résumé s'affichent un par ligne |
| 1.0.5 | Le vidage de la corbeille est retenté jusqu'à 3 fois : le Finder ou Spotlight peut recréer un fichier caché pendant la suppression (erreur « Directory not empty »). En cas d'échec, le message indique ce qui reste. L'alerte sur les liens symboliques donne un exemple de chemin |
| 1.0.4 | macOS : un dossier dont le nom accentué est enregistré sous une autre forme sur le disque (HFS+, dossier cloud) n'est plus vu comme déplacé, puis recopié, à chaque sauvegarde. Scripts de sauvegarde et de copie de disque. Les scripts sont rangés dans un dossier par système : `macOS`, `Linux` et `Windows`. Tous les scripts : le chemin du fichier en cours de copie s'affiche sur sa propre ligne, sous la barre de progression, au lieu d'être tronqué |
| 1.0.3 | Nouveau script `copie-disque-a-disque-macOS.sh` : copie d'un disque de sauvegarde vers un second disque (copie N-1), avec vérification du sens de la copie et fichier « Dernière sauvegarde » |
| 1.0.2 | La corbeille est déverrouillée avant d'être vidée (ACL, verrouillage, lecture seule conservés par la copie d'une sauvegarde iPhone) |
| 1.0.1 | Les liens symboliques présents dans une sauvegarde (par exemple `node_modules/.bin`) ne bloquent plus le dossier : ils sont retirés au lancement |
| 1.0.0 | Première version publique : macOS, Linux et Windows |

## Licence

MIT. Utilise-les, modifie-les et partage-les librement.

---

# English version

*Sillage* is French for a boat's wake: the trail it leaves behind. Sillage backup keeps that trail for your folders: a faithful copy on an encrypted drive, updated at each run, where nothing that disappears is erased before the next backup.

Three scripts to back up several folders to an encrypted external drive: one for macOS, one for Linux and one for Windows. They work the same way and need almost nothing to install.

Each script compares every folder with its backup, shows exactly what is about to change, waits for your approval, then copies only what changed. Deleted or replaced files don't vanish right away: they are set aside on the drive until the next backup.

The scripts also handle a synced cloud folder and an unlocked Cryptomator vault, but they adapt to any folders by editing a few lines.

A fourth script, for macOS, then copies that backup drive to a second drive, to keep a spare copy (N-1 copy). It checks that the copy goes in the right direction: an older drive can never overwrite the most recent one. See [Disk-to-disk copy](#disk-to-disk-copy-macos).

**Current version: 1.0.9** ([version history](#version-history)).

**Language note:** the scripts' messages, comments and settings are in French. This section explains everything you need. The main settings are `DISQUE` (backup drive), `NOMS` (names), `SOURCES`, `DESTINATIONS`, `EXCLUSIONS`, `COFFRE` (vault) and `CORBEILLE_NOM` (recycle folder). To start a backup, type `oui` ("yes"); to answer the other questions, type `o` (yes) or `n` (no).

![HTML report shown before the backup](Exemple%20de%20rapport.png)

*Sample report: a renamed photo folder is moved on the drive instead of being copied again.*

## Choosing your version

| System | File | Language | To install |
|---|---|---|---|
| macOS | [`macOS/sauvegarde-universal-macOS.sh`](macOS/sauvegarde-universal-macOS.sh) | zsh | nothing |
| Linux | [`Linux/sauvegarde-universal-Linux.sh`](Linux/sauvegarde-universal-Linux.sh) | zsh | zsh, if not already there |
| Windows 10 or 11 | [`Windows/sauvegarde-universal-Windows.ps1`](Windows/sauvegarde-universal-Windows.ps1) | PowerShell 5.1 or 7 | nothing (PowerShell 5.1 ships with Windows) |
| macOS, disk-to-disk copy | [`macOS/copie-disque-a-disque-macOS.sh`](macOS/copie-disque-a-disque-macOS.sh) | zsh | nothing |

Each system has its own folder in the repository: `macOS`, `Linux` and `Windows`. For backups, you only need the file for your system. Behaviour, confirmations, report and recycle folder are the same everywhere. The disk-to-disk copy script is optional.

## What it does

- **Three confirmations before any change**: locations, the Cryptomator vault, then the detailed changes.
- **A clear analysis**: a summary in the terminal and an HTML report opened in the browser, with charts, the most affected folders, moves (before → after) and detailed lists.
- **Faster reading**: on macOS and Linux, the source and the backup are read at the same time. During the analysis, a line shows the number of files read and the elapsed time.
- **Incremental copy**: only new or modified files are copied.
- **Move and rename detection**: a reorganised folder is moved on the drive, not copied again. Reorganising 100 GB of photos takes seconds instead of hours.
- **A backup recycle folder**: deleted files and old versions of modified files are kept in a folder at the root of the drive. It is emptied at the start of the next backup.
- **A three-line progress bar**: percentage, amount copied and live speed; then amount, file count and time left; then the path of the file being copied, across the whole window width.
- **The time of each step**: analysis, emptying the recycle folder, deletions and moves, copy and check, then the total duration. Time spent answering questions isn't counted.
- **Optional iPhone backup**: at the end, the script offers to copy the iPhone's local backup, after comparing its date and size with the one on the drive.
- **Resume after an interruption**: Ctrl + C, unplugged drive, computer shut down… just run the script again. It only copies what is missing, and doesn't empty the recycle folder until the interrupted backup is complete.
- **A final check**: every folder is compared with its source again after the copy, including the file count, with a progress bar as for the copy.
- **No system files**: `.DS_Store`, `Thumbs.db`, `desktop.ini`, Spotlight index, drive trash folders, Office or LibreOffice lock files, unfinished downloads…

## Requirements

### macOS

- macOS, with the zsh shell (default since macOS Catalina).
- A backup drive mounted in `/Volumes`, ideally encrypted (encrypted APFS). The script checks encryption with `diskutil` and warns you if it isn't confirmed.

### Linux

- zsh: `sudo apt install zsh` (Debian, Ubuntu), `sudo dnf install zsh` (Fedora), `sudo pacman -S zsh` (Arch).
- The basic tools found on every common distribution: GNU coreutils (or Ubuntu's Rust uutils), findutils, util-linux (`mountpoint`, `findmnt`, `lsblk`).
- A mounted backup drive, ideally encrypted with LUKS. The script checks encryption with `lsblk` and warns you if it isn't detected.
- Optional: `xdg-open` to open the report in the browser, and `systemd-inhibit` to prevent sleep.

### Windows

- Windows 10 or 11, with PowerShell 5.1 (ships with Windows) or PowerShell 7. Microsoft has announced that PowerShell 5.1 will no longer be installed by default after Windows 11 26H2: the script also works with PowerShell 7, which is the recommended choice.
- If Smart App Control or a company policy forces PowerShell's restricted mode on unsigned scripts, the script cannot work. It detects this and stops without changing anything.
- A plugged-in backup drive with a drive letter (`E:\`, for example), ideally encrypted with BitLocker. The script checks BitLocker and warns you if it isn't confirmed.
- The drive must be formatted as NTFS or exFAT. Avoid FAT32: it limits files to 4 GB and shifts dates when the clocks change, which would copy everything again twice a year.

## Getting started

1. Download the file for your system, from its folder in the repository (`macOS`, `Linux` or `Windows`), and put it wherever you like, for example in your home folder.
2. Open it with a plain-text editor: VS Code, BBEdit, Notepad, gedit… On macOS, avoid TextEdit: it may replace straight quotes `"` with curly quotes, and the script would no longer work.
3. Edit the **CONFIGURATION** part at the top of the file, following [Configuring the scripts](#configuring-the-scripts) below.
4. Run the script (see [Usage](#usage)). Nothing changes until you type `oui`, so a first run is a safe way to check your settings.

On the first run:

- **macOS**: macOS may ask whether Terminal can access your Documents or a removable volume. Allow it.
- **Windows**: keep the file in UTF-8 with BOM, its original encoding. Notepad and VS Code keep it. Otherwise, accented characters would display incorrectly in PowerShell 5.1.

## Configuring the scripts

Everything is set in the **CONFIGURATION** part at the top of the script. Only two things are required: the backup drive (step 1) and the folders to back up (step 2). The lines involved are marked « À MODIFIER » ("to edit"). Everything else can keep its default value.

### Step 1: the backup drive

Replace `NOM_DU_DISQUE` (or `X:\` on Windows) with your drive:

| System | Line to edit | How to find the right value |
|---|---|---|
| macOS | `DISQUE="/Volumes/NOM_DU_DISQUE"` | The drive's name as shown in the Finder, or the `ls /Volumes` command |
| Linux | `DISQUE="/media/$USER/NOM_DU_DISQUE"` | The `findmnt -l` or `lsblk -f` command. A USB drive is usually mounted in `/media/$USER/NAME` (Debian, Ubuntu) or `/run/media/$USER/NAME` (Fedora, Arch) |
| Windows | `$DISQUE = "X:\"` | The drive letter in File Explorer, "This PC" (for example `E:\`). A folder on that drive also works: `E:\Backups` |

The backup recycle folder is created in this location.

### Step 2: the folders to back up

Folders are described by **four lists read as columns**: the 1st value of each list describes the 1st folder, the 2nd value the 2nd folder, and so on.

| List | Role | Example |
|---|---|---|
| `NOMS` | Short name shown in the summary. A plain name, without `/`, `\` or `:`. It is also used as a subfolder in the recycle folder | `"Documents"` |
| `SOURCES` | Folder to back up, as a full path. `$HOME` (macOS, Linux) or `$env:USERPROFILE` (Windows) is your home folder | `"$HOME/Documents"` |
| `DESTINATIONS` | Backup folder, **relative to the drive**: `"Documents"` gives `/Volumes/NOM_DU_DISQUE/Documents`. It is created if it doesn't exist | `"Documents"` |
| `EXCLUSIONS` | Subfolders of the source to skip, relative to the source, separated by `;`. `""` = nothing to skip | `"Virtual Machines"` |

To find a folder's full path:

- **macOS**: drag the folder into a Terminal window, its path appears;
- **Linux**: in the file manager, Ctrl + L shows the open folder's path;
- **Windows**: in File Explorer, right-click the folder > "Copy as path" (the path is copied with its quotes).

Default configuration: only the Documents folder is backed up.

```zsh
# macOS and Linux: values separated by spaces
NOMS=(          "Documents" )
SOURCES=(       "$HOME/Documents" )
DESTINATIONS=(  "Documents" )
EXCLUSIONS=(    "" )
```

```powershell
# Windows: values separated by commas
$NOMS =         @( "Documents" )
$SOURCES =      @( "$env:USERPROFILE\Documents" )
$DESTINATIONS = @( "Documents" )
$EXCLUSIONS =   @( "" )
```

#### Adding a folder

Add a value **at the end of each of the four lists**, even if there is nothing to skip (then put `""` in `EXCLUSIONS`). Example: adding the Pictures folder.

```zsh
# macOS and Linux
NOMS=(          "Documents"         "Pictures" )
SOURCES=(       "$HOME/Documents"   "$HOME/Pictures" )
DESTINATIONS=(  "Documents"         "Pictures" )
EXCLUSIONS=(    ""                  "" )
```

```powershell
# Windows: don't forget the comma between two values
$NOMS =         @( "Documents",                   "Pictures" )
$SOURCES =      @( "$env:USERPROFILE\Documents",  "$env:USERPROFILE\Pictures" )
$DESTINATIONS = @( "Documents",                   "Pictures" )
$EXCLUSIONS =   @( "",                            "" )
```

The spaces that align the columns are optional: they are only there for readability.

#### Removing a folder

Delete its value **in each of the four lists**, at the same position. Its existing backup on the drive is neither updated nor erased: delete it yourself if you no longer want it.

#### Changing a location

Edit the value in `SOURCES` (the original folder) or in `DESTINATIONS` (the folder on the drive). If you change a destination, the next backup copies everything again into the new folder. The old one stays on the drive: delete it yourself, or rename it on the drive beforehand to avoid copying everything again.

For a one-off change without editing the script, answer `n` at confirmation 1: the script then asks for each location in turn, for this run only.

#### Skipping subfolders

Give their path relative to the source, separated by `;`: `"Virtual Machines;Downloads/Old"`. On Windows, both `/` and `\` work. A skipped folder is neither copied nor deleted on the drive.

#### Rules checked at startup

If one of these rules isn't met, the script stops with a clear message before touching anything:

- the four lists have the same number of values;
- each source is a full path, and none is on the backup drive;
- each destination is relative to the drive and doesn't contain `..`;
- two destinations are never inside one another (`Cloud` and `Cloud/Vault`, for example), and none overlaps the recycle folder.

### Step 3 (optional): a Cryptomator vault

If one of the folders is an unlocked Cryptomator vault, put its name (the one in `NOMS`) in `COFFRE`. The script will check that it is unlocked before each backup (confirmation 2). Leave `COFFRE=""` if you have none.

Its source is the mount point of the unlocked vault:

- **macOS**: `/Volumes/VAULT_NAME`;
- **Windows**: the drive letter given by Cryptomator, for example `Z:\`;
- **Linux**: the mount point shown in Cryptomator, in the vault's options.

If the vault's encrypted folder sits inside a folder you also back up (a cloud folder, for example), skip it there: its content is already backed up, decrypted, through the mounted vault. Full example with Documents, a cloud folder and a vault:

```zsh
# macOS (on Linux, only DISQUE and the vault's source change)
DISQUE="/Volumes/Backup Drive"
NOMS=(          "Documents"         "Cloud"                      "Vault" )
SOURCES=(       "$HOME/Documents"   "$HOME/PATH/CLOUD_FOLDER"    "/Volumes/VAULT_NAME" )
DESTINATIONS=(  "Documents"         "Cloud/Files"                "Cloud/Vault" )
EXCLUSIONS=(    "Virtual Machines"  "VAULT_ENCRYPTED_FOLDER"     "" )
COFFRE="Vault"
```

```powershell
# Windows
$DISQUE = "E:\"
$NOMS =         @( "Documents",                   "Cloud",                          "Vault" )
$SOURCES =      @( "$env:USERPROFILE\Documents",  "$env:USERPROFILE\CLOUD_FOLDER",  "Z:\" )
$DESTINATIONS = @( "Documents",                   "Cloud\Files",                    "Cloud\Vault" )
$EXCLUSIONS =   @( "Virtual Machines",            "VAULT_ENCRYPTED_FOLDER",         "" )
$COFFRE = "Vault"
```

### Step 4 (optional): the iPhone backup

At the end of each backup, the script offers to copy the iPhone's local backup (see [iPhone backup](#4-iphone-backup-optional)).

| Setting | Role |
|---|---|
| `IPHONE_SOURCE` | Folder that contains the iPhone backups. Set `""` to never offer this step |
| `IPHONE_DESTINATION` | Destination folder, relative to the drive (default `Sauvegarde iPhone`) |

Default value of `IPHONE_SOURCE`:

- **macOS**: `$HOME/Library/Application Support/MobileSync/Backup`, the standard location. Nothing to change.
- **Windows**: `$env:USERPROFILE\Apple\MobileSync\Backup`, the standard location. If this folder doesn't exist, the script tries the one used by iTunes downloaded from Apple's website. Nothing to change.
- **Linux**: `""`, the step is disabled. To enable it, give the folder used with `idevicebackup2 backup FOLDER`.

### Other settings (optional)

| Setting | Role |
|---|---|
| `CORBEILLE_NOM` | Name of the recycle folder that receives removed files, at the root of the drive. A plain name |
| `SEUIL_ALERTE` | Percentage of files removed from a destination above which a warning is shown (30 by default) |
| `FICHIERS_IGNORES` | Technical files never backed up, one pattern per line (`*` = anything). To add one, add a line, for example `'*.tmp'` |
| `DOSSIERS_IGNORES` | System folders never scanned, wherever they are |

## Usage

**macOS and Linux**, in the terminal, from the script's folder:

```zsh
zsh sauvegarde-universal-macOS.sh
zsh sauvegarde-universal-Linux.sh
```

Or, after a `chmod +x` on the file: `./sauvegarde-universal-macOS.sh`.

**Windows**, in PowerShell, from the script's folder:

```powershell
powershell -ExecutionPolicy Bypass -File .\sauvegarde-universal-Windows.ps1
```

`-ExecutionPolicy Bypass` allows this script for this run only, without changing the Windows setting. With PowerShell 7, replace `powershell` with `pwsh`.

### 1. Locations

The script shows the drive (and whether it is encrypted), each source with its destination and exclusions, and the recycle folder's location.

If you answer `n`, it asks for each location in turn. Drag a folder into the window or type its path, or press Enter to keep the current value. These changes apply to this run only: to make them permanent, edit the configuration.

### 2. Cryptomator vault

The script checks that the vault is unlocked (reachable and not empty), then asks you to confirm. If it is locked, unlock it in Cryptomator and press Enter, or type `i` to run the backup without it. Its existing backup is then left untouched.

### 3. Analysis and start

The script compares each source with its backup, then shows:

- in the terminal, a summary per folder: new, modified, moved, deleted, unchanged, most affected folders;
- in the browser, a detailed report with charts and lists. It is a temporary file, deleted when the script ends. On Linux without a graphical display, the script only shows its location.

It also shows the free space and, if there is one, the size of the recycle folder about to be emptied. Type `oui` to start the backup. Any other answer cancels without changing anything.

### 4. iPhone backup (optional)

At the end, whether the folder backup ran, was cancelled or had nothing to do, the script asks whether to also copy the iPhone backup. For each device found in `IPHONE_SOURCE`, it shows:

- the date and size of the backup on the computer, and whether it is encrypted;
- the date and size of the backup with the same name on the drive, if there is one;
- which one is more recent.

Then it asks what you want to do:

- **no backup on the drive**: full copy;
- **an older backup on the drive**: it is moved to the recycle folder, the script checks it is there, then copies the computer's backup;
- **an identical or more recent backup on the drive**: the script tells you and asks whether you want to replace it anyway.

The copy is first made under a hidden temporary name. It is renamed only once the file count and total size have been checked, so an interrupted copy can never pass for a complete backup. If there isn't enough space to keep the old backup in the recycle folder, the script offers to delete it permanently instead, with a separate confirmation. During the copy, don't start a new iPhone backup.

Where the iPhone backup is:

- **macOS**: made by the Finder, in `~/Library/Application Support/MobileSync/Backup`. macOS protects this folder: for the script to read it, allow Terminal in **System Settings > Privacy & Security > Full Disk Access**.
- **Windows**: made by the Apple Devices app or iTunes, in `%USERPROFILE%\Apple\MobileSync\Backup`. If this folder doesn't exist, the script tries the one used by iTunes downloaded from Apple's website: `%APPDATA%\Apple Computer\MobileSync\Backup`.
- **Linux**: there is no standard location. A backup is made with `idevicebackup2 backup FOLDER` (package `libimobiledevice-utils`). Put this `FOLDER` in `IPHONE_SOURCE` to enable the step.

## Disk-to-disk copy (macOS)

`copie-disque-a-disque-macOS.sh`, in the `macOS` folder, makes a second drive identical to your backup drive. This gives you a spare copy (N-1 copy) that you can keep somewhere else. It works like the backup scripts: analysis, HTML report, move detection, recycle folder, progress bar, resume after an interruption and final check. The origin drive is **never changed**.

### Configuration

| Setting | Role |
|---|---|
| `DISQUE_ORIGINE` | The most up-to-date drive, which is copied. For example `/Volumes/ORIGIN_DRIVE_NAME`. **To edit** |
| `DISQUE_COPIE` | The N-1 drive, which receives the copy. Its content becomes identical to the origin's. **To edit** |
| `UUID_ORIGINE`, `UUID_COPIE` | Optional but recommended: each drive's volume UUID. The script refuses to copy if a plugged-in drive doesn't match, even if it has the right name |
| `EXCLUSIONS` | Folders of the origin drive not to copy, separated by `;`. By default, the backup scripts' recycle folder |
| `CORBEILLE_NOM` | Name of the recycle folder on the copy drive (default `_Corbeille de la derniere copie`) |
| `SEUIL_ALERTE` | Percentage of files removed from the copy above which a warning is shown |

To find a plugged-in drive's volume UUID:

- the script shows it at confirmation 1;
- in Terminal: `diskutil info "/Volumes/DRIVE_NAME" | grep "Volume UUID"`;
- in Disk Utility: select the volume, then File > Get Info, "Volume UUID" line.

The UUID changes if the drive is reformatted: update the value then.

### Usage

```zsh
zsh copie-disque-a-disque-macOS.sh
```

1. **Confirmation 1, the drives**: the script shows the origin and the copy, their UUID, their encryption and the copy direction (`Origin → Copy`), then asks you to confirm.
2. **Check 2, the copy direction**: the script compares the dates on both drives and stops if the copy contains anything more recent than the origin (see below).
3. **Confirmation 3, start**: summary, HTML report, then `oui` to start the copy.

### Copy direction check

Before any change, the script checks that the older drive won't overwrite the most recent one:

1. **The drives**: both must be plugged in and different. If UUIDs are set, they must match.
2. **The ID card**: at each copy, the script writes a small hidden `.sillage-copie` file at the root of the copy drive. If the drive set as origin carries this file, the drives are swapped: the script stops.
3. **The dates**: if the copy contains a file more recent than the origin (modified on the copy, or added after the origin's last change), the script stops and lists these files. Nothing is changed.

If you ever want to swap the two drives' roles, first delete the `.sillage-copie` file from the drive that becomes the origin.

### "Dernière sauvegarde" file

After each copy, a dated text file is written at the root of the copy drive, for example `2026-12-06 - Dernière sauvegarde.txt` ("last backup"). It shows:

- the copy date, both drives and the result;
- the list of added, modified, moved and deleted files, created and removed folders, and any errors.

It replaces the previous copy's file. If there is nothing to copy, it isn't changed: it keeps the date of the last copy that changed something.

### Messages specific to the disk-to-disk copy

| Message | Meaning |
|---|---|
| `⛔ Le disque d'origine « … » est lui-même une copie` | The origin drive is itself a copy: the drives seem swapped. Check `DISQUE_ORIGINE` and `DISQUE_COPIE`. |
| `⛔ La copie contient … fichier(s) plus récent(s) que l'origine` | The copy contains files more recent than the origin: it was changed after the origin, or the drives are swapped. Recover or delete these files on the copy, then run again. |
| `⛔ … n'est pas le disque d'origine attendu` (or `de copie`) | Not the expected drive: the plugged-in drive's UUID doesn't match `UUID_ORIGINE` (or `UUID_COPIE`). |
| `⛔ … sont le même disque` | `DISQUE_ORIGINE` and `DISQUE_COPIE` point to the same drive. |
| `⚠️ Le disque de copie n'est pas vide et n'a jamais reçu de copie de ce script` | First copy to a drive already in use: what doesn't exist on the origin goes to the recycle folder. You can cancel. |
| `⚠️ Le disque de copie a été rempli à partir d'un autre disque` | The copy came from another origin drive. You can cancel. |

### Good to know

- The only writes possible without `oui`: when both drives are already identical, the script may update the copy's ID card and remove the marker of an interrupted copy.
- The script copies the whole drive, except system folders and exclusions. It isn't designed for a drive that contains Time Machine backups.
- Symbolic links found on the copy are removed at start, as for backups, and listed in the "Dernière sauvegarde" file.

## How changes are detected

A file is considered **modified** if its size or modification date differs from the backup's. This is the method used by Time Machine and rsync: fast, and reliable for everyday use. The script keeps the original date of each copied file, so the next comparison stays accurate. On Windows, dates are compared within 2 seconds, because exFAT drives round dates.

A file is considered **moved or renamed** when:

1. it disappeared from one place in the backup and appeared elsewhere in the source;
2. it has exactly the same size and modification date;
3. its content is identical: full comparison up to 2 MB, otherwise comparison of the first and last megabyte.

When in doubt (several possible matches, or different content), the file is simply copied again. A wrong match is never kept.

On macOS, an accented name can be stored in two ways: "é" as a single character, or "e" followed by an accent. macOS treats them as the same name, and so do the macOS scripts: they compare names in a single form. An accented folder is therefore never seen as moved because the drive (HFS+, for example) or a cloud folder stores it differently.

### Renamed or moved folder

For the script, renaming or moving a folder means moving every file it contains. They are recognised one by one and moved on the drive, without copying. The report groups them by folder: `Photos/2025/Holidays → Photos/2025/Holidays Brittany (14 files)`.

If you also changed things inside that folder:

- unchanged files are moved;
- added files are copied;
- deleted files go to the recycle folder;
- a modified file appears as "new" at its new location, and its old version as "deleted" (in the recycle folder). The result on the drive is the same as for a normal modification.

Empty folders are also created and removed, so the drive's folder tree matches the source's.

## The backup recycle folder

During a backup, everything that would leave the backup is moved to `_Corbeille de la derniere sauvegarde` ("recycle folder of the last backup"), at the root of the drive, keeping the original folder tree:

- files deleted from the source;
- the old version of modified files.

A `_Journal.txt` file lists what was put there and why.

This folder is emptied **at the start of the next backup**, after your confirmation. If you notice a mistake after a backup, recover what you need from it before running the script again.

Exception: if the previous backup was interrupted, the recycle folder is **not** emptied (see below).

## Resuming after an interruption

A backup can stop at any time: Ctrl + C, unplugged drive, closed window, computer shut down or forced to sleep. To finish it, just run the script again.

- **Files already copied**: they are kept. The script compares the sources with the drive again and only copies what is missing. A half-copied file only exists under its hidden temporary name (`.~sauv-…`): it is deleted and copied again.
- **Recycle folder**: at the start of a backup, the script leaves a hidden marker in the recycle folder (`.en_cours_dossiers`, and `.en_cours_iphone` for the iPhone step). It removes it only at the end. If a marker is still there on the next run, confirmation 3 says so. The recycle folder is then kept and added to, instead of being emptied. Nothing put there before the interruption is lost. It will be emptied normally at the following backup.
- **Free space**: when resuming, the space used by the recycle folder isn't counted as available.
- **iPhone backup**: the partial copy stays on the drive in a hidden folder. On the next run, the script shows « une copie interrompue » ("an interrupted copy") and offers to resume it. Identical files (same size and date) aren't copied again. Files that no longer exist on the computer are removed. The old backup stays in the recycle folder until the copy is complete.

## Security

- The script only writes to the destination folders and the recycle folder, all on the backup drive. It never changes the sources.
- Nothing changes before confirmation 3.
- Paths are checked at startup: nested destinations, a source on the drive, the drive inside a source, a destination overlapping the recycle folder.
- If a source is empty while its backup isn't (a badly mounted vault, for example), that folder is skipped so the backup isn't wiped.
- If a backup would remove many files from a destination (more than `SEUIL_ALERTE` %), a warning is shown before the confirmation.
- Free space is checked before copying.
- Each file is first copied under a hidden temporary name, then renamed once the copy is checked. A half-copied file never replaces the good one.
- Sleep is blocked during the backup (`caffeinate` on macOS, `systemd-inhibit` on Linux, `SetThreadExecutionState` on Windows).
- **Symbolic links and junctions on the backup drive**: a link on the drive could make the script write, move or delete files outside the drive. If the path of a destination, the recycle folder or the iPhone backup goes through a link, the script stops. Links found inside a backup (copied earlier by another tool, for example those of a `node_modules` folder) are reported during the analysis, then removed at start, before any other operation. Only the link is removed, never its target, and the target is noted in the recycle folder's log. The script never backs up links: they don't belong in a backup.
- **Deletions never follow links**: the recycle folder and old iPhone backups are deleted without ever following a link or junction. On Windows, the script doesn't use `Remove-Item -Recurse`, which can follow a junction in PowerShell 5.1.
- **Names checked**: `NOMS`, `CORBEILLE_NOM` and the destinations can't contain `..` or a folder separator where none is expected. A configuration mistake can't make the script write outside the drive or the recycle folder.
- **Safe display**: control characters in a file or device name are replaced with `?` in the terminal, and everything is escaped in the HTML report. A booby-trapped name can neither drive the terminal nor inject code into the report.
- **System tools first**: on macOS and Linux, the script uses the tools in `/usr/bin` and `/bin` first. GNU versions installed with Homebrew, for example, can't skew the results.
- Ctrl + C stops cleanly. What was already copied is kept, and the next backup resumes where it stopped, without emptying the recycle folder (see Resuming after an interruption).
- The drive holds a **decrypted** copy of the Cryptomator vault: it must be encrypted itself (FileVault or encrypted APFS on macOS, LUKS on Linux, BitLocker on Windows). The HTML report, which lists file names, is deleted when the script ends. Temporary files are readable only by you.

Tips:

- Prefer an **encrypted** iPhone backup (option in the Finder or the Apple Devices app): an unencrypted backup holds your messages and photos in clear.
- On macOS, the backup drive's Spotlight index contains the content of the decrypted files. It stays on the drive, so it is protected by the drive's encryption. You can turn it off with `sudo mdutil -i off "/Volumes/NOM_DU_DISQUE"`.
- Don't run the script as administrator (`sudo`): it isn't needed.
- If the computer stops abruptly, the script's temporary folder, which contains the list of file names, stays in place until the system cleans it up. Only you can read it.
- Download the scripts from the original repository and review the CONFIGURATION part before the first run. On Windows, `-ExecutionPolicy Bypass` only applies to that run and doesn't change the Windows setting.

## Possible messages

The messages are in French. Here is what they mean:

| Message | Meaning |
|---|---|
| `⛔ Disque de sauvegarde non branché ou verrouillé` | Backup drive not plugged in or locked: plug in and unlock the drive, then press Enter. |
| `⚠️ chiffrement non confirmé` (or `non détecté`) | Encryption not confirmed: the drive doesn't seem to be encrypted. You can continue or cancel. |
| `⚠️ Coffre « … » non déverrouillé` | Vault not unlocked: unlock it in Cryptomator, or type `i` to back up without it. |
| `⛔ … la source est vide alors que la sauvegarde contient …` | The source is empty but the backup isn't: this folder is skipped for safety. Check the source. |
| `⚠️ … % des fichiers de la sauvegarde seraient retirés` | …% of the backup's files would be removed: check the source is complete before typing `oui`. |
| `⛔ Espace insuffisant` | Not enough space: free some space on the drive. |
| `⛔ Impossible de vider la corbeille` | Can't empty the recycle folder: a file blocked the deletion, even after 3 attempts. The « Reste » ("left") line shows which one. Close any window open on the recycle folder, delete it yourself, then run the script again. |
| `impossible de retirer …` or `copie impossible de …` | Can't remove, or can't copy: the drive refused the operation, even after the item was unlocked. The « Détail système » ("system details") line gives the reason. No file is erased in that case, and the script tries again on the next run. |
| `⚠️ … élément(s) illisible(s) ignoré(s)` | Unreadable items skipped: a permissions problem. On macOS, check Terminal's access in System Settings > Privacy & Security. |
| `⚠️ … différence(s) entre la source et la sauvegarde` | Differences between source and backup: files changed during the copy, run the script again. |
| `⛔ Impossible de lire …/MobileSync/Backup` | Can't read the iPhone backup folder: missing folder or access denied. On macOS, give Terminal "Full Disk Access". |
| `⛔ Copie incomplète` (iPhone) | Incomplete copy: the partial copy stays in a hidden `.~sauv-…` folder, and the old backup in the recycle folder. Run the script again: the copy resumes where it stopped. |

Exit code: `0` success or nothing to do, `1` blocking error, `2` backup finished with warnings, `130` interrupted (macOS and Linux).

## Known limitations

- Symbolic links (and, on Windows, junctions) are skipped and reported. On Windows, OneDrive folders aren't affected: they are backed up.
- On macOS and Linux, files whose name contains a line break are skipped and reported. If a folder no longer exists in the source and, on the drive, only holds such files, it is moved to the recycle folder.
- Skipped folders are neither copied nor deleted on the drive. An old backup of a skipped folder stays in place until you delete it.
- A change that alters neither a file's size nor its date isn't detected. This is very rare in practice.
- The copy is checked by size and date, not by a content hash. Silent corruption on the drive isn't detected.
- A symbolic link created on the drive while the script runs, between the check and the copy, isn't detected. That would require write access to the drive during the backup.
- Empty files (0 bytes) aren't recognised as moved: they are copied again, which is instant.
- Report dates use the current time zone: a summer date may appear one hour off.
- On Windows, a rename that only changes letter case (`photo.jpg` → `Photo.jpg`) isn't carried over to the drive, since Windows treats it as the same name.
- On Windows with PowerShell 5.1, paths longer than 260 characters may fail. PowerShell 7 doesn't have this limit.
- On Windows, OneDrive "online-only" files are downloaded during the copy.
- The first backup copies everything and can take a long time on a hard disk drive. The next ones are much faster.

## Test status

All three versions were tested on sample data:

- first backup, renamed folder, modified, deleted and read-only files;
- locked files and folders, or protected against deletion (macOS), on a test drive that enforces these protections;
- names with accents, quotes and special characters, symbolic links;
- accented names stored in two different forms (macOS), on a test drive that reproduces APFS and HFS+ behaviour;
- interruption (Ctrl + C and hard kill) then resume, iPhone backup with resume;
- security: links planted in a backup (to an outside folder, and `node_modules/.bin`-style links), in a destination path and in the recycle folder, file name containing escape sequences, invalid folder name.

| System | Tested with | Not tested |
|---|---|---|
| macOS 26 Tahoe, macOS 27 | An environment that simulates the macOS commands | A real Mac running macOS 27 |
| Ubuntu 26.04 LTS and 26.10 | Real tools, real mount points. GNU coreutils 9.4, uutils 0.8 (Ubuntu 26.04 at release) and uutils 0.13 (Rust tools used by Ubuntu 26.10) | Real LUKS encryption (simulated) |
| Windows 11 26H2 | PowerShell 7.4 and 7.7 on Linux. PowerShell 5.1 compatibility analysis with PSScriptAnalyzer: no issues | A real PC: BitLocker, drive letters, sleep blocking, opening the report, running on PowerShell 5.1 |
| Disk-to-disk copy (macOS) | An environment that simulates the macOS commands: first copy, changes, swapped drives, newer file on the copy, wrong UUID, same drive, links, interruption and resume, "Dernière sauvegarde" file. The origin drive is never changed. Also tested by the author on a real Mac with two drives | — |

Feedback from a real Mac or Windows PC is welcome.

## Version history

| Version | Changes |
|---|---|
| 1.0.9 | An item that is locked or protected on the drive ("Locked" in the Finder, deletion denied, read-only folder) is unlocked, then moved or sent to the recycle folder, instead of causing the « impossible de retirer » ("can't remove") error. A file that is locked in the source is now copied. macOS and Linux scripts |
| 1.0.8 | Analysis: while reading, a line shows the number of files read and the elapsed time. The macOS and Linux scripts read the source and the backup (or both drives) at the same time, for the analysis as for the final check: on two different drives, reading takes the time of the slower one instead of the sum of both |
| 1.0.7 | A folder that no longer exists in the source, but still holds files the script ignores on the drive (name with a line break, system file), is moved to the recycle folder instead of causing the « dossier non vide conservé » error at every run. macOS and Linux scripts |
| 1.0.6 | The time of each step is shown (analysis, emptying the recycle folder, deletions and moves, copy, check), along with the total duration, as "1 h 02 min 05 s". The progress bar now uses three lines, with a better time-left estimate when many small files remain. The final check also has a progress bar. Moves in the summary are listed one per line |
| 1.0.5 | Emptying the recycle folder is retried up to 3 times: the Finder or Spotlight may recreate a hidden file during the deletion ("Directory not empty" error). On failure, the message shows what is left. The symbolic link warning gives an example path |
| 1.0.4 | macOS: a folder whose accented name is stored in another form on the drive (HFS+, cloud folder) is no longer seen as moved, then copied again, at every backup. Backup and disk-to-disk copy scripts. The scripts are now in one folder per system: `macOS`, `Linux` and `Windows`. All scripts: the path of the file being copied now has its own line below the progress bar, instead of being cut short |
| 1.0.3 | New `copie-disque-a-disque-macOS.sh` script: copies a backup drive to a second drive (N-1 copy), with copy-direction checks and a "Dernière sauvegarde" file |
| 1.0.2 | The recycle folder is unlocked before being emptied (ACLs, lock flag and read-only state kept when copying an iPhone backup) |
| 1.0.1 | Symbolic links found inside a backup (for example `node_modules/.bin`) no longer block the folder: they are removed at start |
| 1.0.0 | First public release: macOS, Linux and Windows |

## License

MIT. Use, modify and share them freely.
