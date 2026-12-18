#Requires -Version 5.1
#
# Sillage backup – sauvegarde-universal-Windows.ps1
# Sauvegarde incrémentale vers un disque dur chiffré (Windows). Version 1.0.8 · Licence MIT
# Incremental backup to an encrypted drive (Windows). Documentation in French and English: README.md
#
# Lancement, dans PowerShell, depuis le dossier du script (première ligne : PowerShell 5.1, seconde : PowerShell 7) :
#   powershell -ExecutionPolicy Bypass -File .\sauvegarde-universal-Windows.ps1
#   pwsh -ExecutionPolicy Bypass -File .\sauvegarde-universal-Windows.ps1
#
# En bref : le script compare chaque dossier source à sa sauvegarde sur le disque, affiche ce qui va changer (dans la console et dans un rapport HTML), puis, seulement après trois confirmations, copie les nouveautés, déplace ce qui a été déplacé et met de côté ce qui a été supprimé. Rien n'est modifié avant de taper « oui ».
#
# Pour l'adapter, il suffit en principe de modifier la partie CONFIGURATION ci-dessous.
#
# ═══════════════════════════════ CONFIGURATION ═══════════════════════════════
# À adapter avant le premier lancement : DISQUE et les quatre listes NOMS, SOURCES, DESTINATIONS et EXCLUSIONS (lignes marquées « À MODIFIER »). Le reste peut garder ses valeurs par défaut. Le README détaille chaque réglage.

# Disque de sauvegarde : sa lettre de lecteur (visible dans l'Explorateur, « Ce PC »), par exemple "E:\". Un dossier de ce disque est aussi possible, par exemple "E:\Sauvegardes". À MODIFIER.
$DISQUE = "X:\"

# Les quatre listes se lisent en colonnes : la 1re valeur de chaque liste décrit le 1er dossier à sauvegarder, la 2e valeur le 2e dossier, etc. Valeurs entre guillemets, séparées par des virgules.
#   NOMS          nom court affiché, qui sert aussi de sous-dossier dans la corbeille (un simple nom, sans « \ », « / » ni « : »)
#   SOURCES       dossier d'origine (chemin complet ; $env:USERPROFILE = ton dossier utilisateur)
#   DESTINATIONS  dossier de sauvegarde, RELATIF au disque ci-dessus (créé s'il n'existe pas)
#   EXCLUSIONS    sous-dossiers de la source à ignorer, relatifs à la source, séparés par « ; » (ils ne sont ni copiés ni supprimés côté disque). "" = aucun.
# Ajouter un dossier : ajoute une valeur à la fin de CHACUNE des quatre listes (mets "" dans EXCLUSIONS s'il n'y a rien à exclure).
# Retirer un dossier : supprime sa valeur dans CHACUNE des quatre listes. Sa sauvegarde déjà sur le disque n'est pas effacée.
# À MODIFIER : par défaut, seul le dossier Documents est sauvegardé.
$NOMS =         @( "Documents" )
$SOURCES =      @( "$env:USERPROFILE\Documents" )
$DESTINATIONS = @( "Documents" )
$EXCLUSIONS =   @( "" )

# Deux destinations ne peuvent pas être l'une dans l'autre (« Cloud » et « Cloud\Coffre », par exemple) : le script refuse de démarrer.
#
# Exemple avec trois dossiers : Documents (sans les machines virtuelles), un dossier cloud synchronisé (sans le dossier chiffré d'un coffre Cryptomator) et ce coffre une fois déverrouillé (Cryptomator le monte sous une lettre de lecteur, par exemple Z:\).
#   $NOMS =         @( "Documents",                   "Cloud",                         "Coffre" )
#   $SOURCES =      @( "$env:USERPROFILE\Documents",  "$env:USERPROFILE\DOSSIER_CLOUD", "Z:\" )
#   $DESTINATIONS = @( "Documents",                   "Cloud\Fichiers",                "Cloud\Coffre" )
#   $EXCLUSIONS =   @( "Machines virtuelles",         "DOSSIER_CHIFFRE_DU_COFFRE",     "" )
#   $COFFRE = "Coffre"

# Nom (dans NOMS) du coffre Cryptomator, vérifié à la confirmation 2. Vide = aucun.
$COFFRE = ""

# Dossier, à la racine du disque, qui reçoit les fichiers supprimés et les anciennes versions des fichiers modifiés. Il est vidé au début de la sauvegarde suivante.
$CORBEILLE_NOM = "_Corbeille de la derniere sauvegarde"

# Sauvegarde locale de l'iPhone (faite par iTunes ou l'app Appareils Apple). À la fin du script, une question propose de la copier sur le disque. Chaque appareil y a un dossier à son identifiant (par exemple 00008110-XXXXXXXXXXXXXXXX). Laisser IPHONE_SOURCE vide pour ne jamais le proposer.
# Emplacement standard (app Appareils Apple ou iTunes du Microsoft Store). Si ce dossier n'existe pas, le script essaie celui d'iTunes téléchargé sur le site d'Apple : $env:APPDATA\Apple Computer\MobileSync\Backup.
$IPHONE_SOURCE = "$env:USERPROFILE\Apple\MobileSync\Backup"
$IPHONE_DESTINATION = "Sauvegarde iPhone"   # relatif au disque

# Alerte si une sauvegarde retirerait plus de ce pourcentage de fichiers d'une destination (par exemple si une source est incomplète ou si un coffre est mal monté).
$SEUIL_ALERTE = 30

# Fichiers ignorés partout, à la source comme sur le disque (* = n'importe quoi).
# Ce sont des fichiers techniques du système ou d'applications, inutiles dans une sauvegarde.
$FICHIERS_IGNORES = @(
  'Thumbs.db'       # miniatures de l'Explorateur
  'desktop.ini'     # réglages d'affichage des dossiers
  '~$*'             # fichiers de verrouillage de Microsoft Office
  '.~lock.*#'       # fichiers de verrouillage de LibreOffice
  '*.crdownload'    # téléchargements Chrome et Edge non terminés
  '*.part'          # téléchargements Firefox non terminés
  '.DS_Store'       # fichiers techniques de macOS (clé USB partagée avec un Mac)
  '._*'
)
# Dossiers système ignorés partout, avec tout leur contenu.
$DOSSIERS_IGNORES = @(
  '$RECYCLE.BIN', 'System Volume Information', 'Found.000',
  '.Spotlight-V100', '.fseventsd', '.Trashes', '.TemporaryItems'
)
# ══════════════════════════════════════════════════════════════════════════════

# À partir d'ici, rien n'a besoin d'être modifié pour un usage normal.

$ErrorActionPreference = 'Continue'
# Smart App Control ou une stratégie d'entreprise (App Control, AppLocker) peut faire tourner PowerShell en mode restreint (« ConstrainedLanguage ») pour les scripts non signés. Ce script utilise directement .NET : il ne peut pas fonctionner dans ce mode, et le dit clairement.
if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') {
  Write-Host "⛔ PowerShell fonctionne ici en mode restreint ($($ExecutionContext.SessionState.LanguageMode)), sans doute à cause de Smart App Control ou d'une stratégie de sécurité de l'entreprise."
  Write-Host "   Le script ne peut pas fonctionner dans ce mode. Rien n'a été modifié."
  exit 1
}
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
$NOMS = @($NOMS); $SOURCES = @($SOURCES); $DESTINATIONS = @($DESTINATIONS); $EXCLUSIONS = @($EXCLUSIONS)
$NP = $NOMS.Count
$EstWindows = ($env:OS -eq 'Windows_NT')
$DS = [IO.Path]::DirectorySeparatorChar
# Sous Windows, les noms de fichiers ne distinguent pas majuscules et minuscules.
if ($EstWindows) { $CMP = [StringComparer]::OrdinalIgnoreCase; $CMPT = [StringComparison]::OrdinalIgnoreCase }
else             { $CMP = [StringComparer]::Ordinal;           $CMPT = [StringComparison]::Ordinal }
$INV = [Globalization.CultureInfo]::InvariantCulture
$EPOCH = New-Object DateTime 1970, 1, 1, 0, 0, 0, ([DateTimeKind]::Utc)
$Couleurs = -not [Console]::IsOutputRedirected
$GROS = 50000000   # au-delà (50 Mo), un fichier est copié par morceaux pour faire avancer la barre

# ─────────────────────────────── Outils ───────────────────────────────
# Les caractères de contrôle (séquences d'échappement d'un nom piégé, par exemple) sont remplacés par « ? » avant affichage : un nom de fichier ou d'appareil ne peut pas piloter la console.
function Propre([string]$t) { $t -replace '[\x00-\x08\x0B-\x1F\x7F]', '?' }
function Ecrit([string]$t = '', [string]$c = '', [switch]$n) {
  $t = Propre $t
  if ($c -and $Couleurs) { Write-Host $t -ForegroundColor $c -NoNewline:$n } else { Write-Host $t -NoNewline:$n }
}
function Erreur([string]$t) { Ecrit "⛔ $t" Red }
function Alerte([string]$t) { Ecrit "⚠️  $t" Yellow }
function Ok([string]$t)     { Ecrit "✓ $t" Green }
function Titre([string]$t)  { Ecrit ''; Ecrit $t Cyan }
function Gris([string]$t)   { Ecrit $t DarkGray }

# Lecture d'une réponse au clavier ; fin de l'entrée = arrêt.
function Lire { $r = [Console]::In.ReadLine(); if ($null -eq $r) { exit 1 }; return $r.Trim() }

function Demander([string]$q) {   # Demander "question" → $true si oui
  while ($true) {
    Ecrit "$q (o/n) : " -n
    $r = (Lire).ToLower()
    if ($r -in 'o', 'oui', 'y', 'yes') { return $true }
    if ($r -in 'n', 'non', 'no') { return $false }
    Ecrit 'Réponds o ou n.'
  }
}

# Lit un chemin (on peut glisser un dossier dans la fenêtre) ; Entrée seule = $null (inchangé).
function LireChemin([string]$invite) {
  Ecrit "$invite " -n
  $r = (Lire).Trim('"', "'")
  if (-not $r) { return $null }
  if ($r.Length -gt 3) { $r = $r.TrimEnd('\', '/') }
  return $r
}

function Taille([double]$o) {   # octets → texte lisible (base 1000, comme l'Explorateur en ko/Mo/Go)
  $u = 'o', 'ko', 'Mo', 'Go', 'To'; $i = 0
  while ($o -ge 1000 -and $i -lt 4) { $o /= 1000; $i++ }
  if ($i -eq 0) { return ('{0} o' -f [long][math]::Floor($o)) }
  return ($o.ToString('0.0', $INV).Replace('.', ',') + ' ' + $u[$i])
}
function Nombre([long]$n) { [regex]::Replace([string]$n, '(?<=\d)(?=(\d{3})+$)', ' ') }   # 12345 → « 12 345 »
function Duree([double]$s) {   # secondes → « 3 min 20 s », « 1 h 45 » : temps restant estimé
  $s = [long][math]::Floor($s)
  if ($s -lt 60) { return "$s s" }
  if ($s -lt 3600) { return ('{0} min {1} s' -f [math]::Floor($s / 60), ($s % 60)) }
  return ('{0} h {1:00}' -f [math]::Floor($s / 3600), [math]::Floor(($s % 3600) / 60))
}
function Chrono([double]$s) {   # secondes → « 42 s », « 3 min 05 s », « 1 h 02 min 05 s » : temps d'une étape
  $s = [long][math]::Floor($s)
  if ($s -ge 3600) { return ('{0} h {1:00} min {2:00} s' -f [math]::Floor($s / 3600), [math]::Floor(($s % 3600) / 60), ($s % 60)) }
  if ($s -ge 60) { return ('{0} min {1:00} s' -f [math]::Floor($s / 60), ($s % 60)) }
  return "$s s"
}
function Temps([string]$libelle, [Diagnostics.Stopwatch]$chrono) { Ecrit "  $libelle : $(Chrono $chrono.Elapsed.TotalSeconds)" }   # Temps 'Temps de copie' CHRONOMÈTRE
function Norm([string]$p) { ([IO.Path]::GetFullPath($p)).TrimEnd('\', '/') }
function Dans([string]$a, [string]$b) {   # Dans A B : A est B ou se trouve dans B
  ((Norm $a) + $DS).StartsWith((Norm $b) + $DS, $CMPT)
}
function Joindre([string]$a, [string]$b) { if (-not $b) { return $a }; [IO.Path]::Combine($a, $b) }
function Secondes([datetime]$d) { [long][math]::Floor(($d.ToUniversalTime() - $EPOCH).TotalSeconds) }
function DateLisible([long]$s) { $EPOCH.AddSeconds($s).ToLocalTime().ToString('yyyy-MM-dd HH:mm') }
function Parent([string]$p) { $i = $p.LastIndexOf($DS); if ($i -lt 0) { return '' }; $p.Substring(0, $i) }
function NomSeul([string]$p) { $i = $p.LastIndexOf($DS); $p.Substring($i + 1) }

# Suppression d'un fichier, même en lecture seule.
function SupprimerFichier([string]$f) {
  try { if ([IO.File]::Exists($f)) { [IO.File]::SetAttributes($f, [IO.FileAttributes]::Normal); [IO.File]::Delete($f) } } catch {}
}

# Suppression d'un dossier et de son contenu, sans jamais suivre un lien ou une jonction :
# un lien est retiré, sa cible n'est pas touchée. (Remove-Item -Recurse de PowerShell 5.1 peut, lui, suivre une jonction et effacer le contenu de sa cible.)
function SupprimerDossier([string]$d) {
  $di = [IO.DirectoryInfo]::new($d)
  if (-not $di.Exists) { return }
  if ($di.Attributes -band [IO.FileAttributes]::ReparsePoint) { try { $di.Delete() } catch {}; return }
  foreach ($e in @($di.EnumerateFileSystemInfos())) {
    if ($e -is [IO.DirectoryInfo]) { SupprimerDossier $e.FullName }
    else {
      try {
        if (-not ($e.Attributes -band [IO.FileAttributes]::ReparsePoint)) { $e.Attributes = [IO.FileAttributes]::Normal }
        $e.Delete()
      } catch {}
    }
  }
  try { $di.Attributes = [IO.FileAttributes]::Directory; $di.Delete() } catch {}
}
# Un lien, une jonction ou un point de montage se trouve-t-il dans ce dossier (sans les suivre) ?
function ContientLien([string]$d) {
  if (-not [IO.Directory]::Exists($d)) { return $false }
  $pile = [Collections.Generic.Stack[string]]::new(); $pile.Push($d)
  while ($pile.Count -gt 0) {
    $x = $pile.Pop()
    try { $entrees = @(([IO.DirectoryInfo]::new($x)).EnumerateFileSystemInfos()) } catch { continue }
    foreach ($e in $entrees) {
      if ($e.Attributes -band [IO.FileAttributes]::ReparsePoint) { if (EstLien $e) { return $true } }
      if ($e -is [IO.DirectoryInfo] -and -not ($e.Attributes -band [IO.FileAttributes]::ReparsePoint)) { $pile.Push($e.FullName) }
    }
  }
  return $false
}
# Un élément existant de ce chemin (relatif au disque) est-il un lien ou une jonction ?
function SansLien([string]$rel) {
  $x = $DISQUE
  foreach ($c in ($rel -split '[\\/]')) {
    if (-not $c) { continue }
    $x = Joindre $x $c
    if (-not (Test-Path -LiteralPath $x)) { return $true }
    try { $a = [IO.File]::GetAttributes($x) } catch { return $true }
    if ($a -band [IO.FileAttributes]::ReparsePoint) { return $false }
  }
  return $true
}

# Place libre sur le disque qui contient ce chemin.
function Libre([string]$chemin) {
  $plein = Norm $chemin; $meilleur = $null
  foreach ($d in [IO.DriveInfo]::GetDrives()) {
    try {
      if ($d.IsReady -and (Dans $plein $d.Name) -and ($null -eq $meilleur -or $d.Name.Length -gt $meilleur.Name.Length)) { $meilleur = $d }
    } catch {}
  }
  if ($meilleur) { return [long]$meilleur.AvailableFreeSpace }
  return [long]0
}

# Le disque (ou le coffre) est-il branché et accessible ?
function Present([string]$chemin) {
  if (-not [IO.Directory]::Exists($chemin)) { return $false }
  if ($EstWindows) { try { return ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($chemin))).IsReady } catch { return $false } }
  return $true
}
function MsgErr($e) { $x = $e.Exception; while ($x.InnerException) { $x = $x.InnerException }; $x.Message }   # message d'erreur d'origine
function NonVide([string]$chemin) { try { return [bool](@([IO.Directory]::EnumerateFileSystemEntries($chemin)).Count) } catch { return $false } }

# Chiffrement BitLocker du disque : $true, $false, ou $null si inconnu.
function DisqueChiffre([string]$chemin) {
  if (-not $EstWindows) { return $null }
  $lettre = ([IO.Path]::GetPathRoot((Norm $chemin))).TrimEnd('\')
  # Sans droits d'administrateur : la propriété « Protection BitLocker » de l'Explorateur (1 = activée, 2 = désactivée, 3 = chiffrement en cours, 5 = suspendue, 6 = activée et verrouillée).
  try {
    $v = (New-Object -ComObject Shell.Application).NameSpace(17).ParseName($lettre).ExtendedProperty('System.Volume.BitLockerProtection')
    if ($v -in 1, 3, 5, 6) { return $true }
    if ($v -eq 2) { return $false }
  } catch {}
  # Avec droits d'administrateur : la commande BitLocker.
  try {
    $b = Get-BitLockerVolume -MountPoint $lettre -ErrorAction Stop
    return ($b.VolumeStatus -ne 'FullyDecrypted')
  } catch {}
  return $null
}

# Témoins d'opération en cours : un fichier caché dans la corbeille, posé au début d'une opération et retiré à la fin. S'il est encore là au lancement suivant, c'est que l'opération a été interrompue (Ctrl + C, disque débranché, coupure…) : la corbeille n'est alors PAS vidée, pour ne rien perdre de ce qui y avait déjà été mis.
function MarquePose([string]$quoi)   { [void][IO.Directory]::CreateDirectory($CORBEILLE); [IO.File]::WriteAllText((Joindre $CORBEILLE ".en_cours_$quoi"), '') }
function MarqueRetire([string]$quoi) { SupprimerFichier (Joindre $CORBEILLE ".en_cours_$quoi") }
function Interrompue { [IO.File]::Exists((Joindre $CORBEILLE '.en_cours_dossiers')) -or [IO.File]::Exists((Joindre $CORBEILLE '.en_cours_iphone')) }
function Journal([string]$t) { [IO.File]::AppendAllText((Joindre $CORBEILLE '_Journal.txt'), "$t`r`n", [Text.Encoding]::UTF8) }

# Lecture complète d'un morceau de fichier (une lecture peut renvoyer moins que demandé).
function LireBloc($fs, [byte[]]$buf, [int]$pos, [int]$nb) {
  $total = 0
  while ($total -lt $nb) { $n = $fs.Read($buf, $pos + $total, $nb - $total); if ($n -le 0) { break }; $total += $n }
  return $total
}
# Empreinte d'un fichier, pour confirmer qu'un fichier déplacé est bien le même :
# tout le contenu s'il fait 2 Mo ou moins, sinon le premier et le dernier mégaoctet (assez fiable une fois la taille et la date identiques, et bien plus rapide).
function Empreinte([string]$f, [long]$sz) {
  try {
    $md5 = [Security.Cryptography.MD5]::Create(); $fs = [IO.File]::OpenRead($f)
    try {
      if ($sz -le 2097152) { $h = $md5.ComputeHash($fs) }
      else {
        $buf = New-Object byte[] 2097152
        $n1 = LireBloc $fs $buf 0 1048576
        [void]$fs.Seek(-1048576, [IO.SeekOrigin]::End)
        $n2 = LireBloc $fs $buf $n1 1048576
        $h = $md5.ComputeHash($buf, 0, $n1 + $n2)
      }
      return [BitConverter]::ToString($h)
    } finally { $fs.Dispose(); $md5.Dispose() }
  } catch { return '' }
}

function IgnoreFichier([string]$n) {
  if ($n -like '.~sauv-*') { return $true }
  foreach ($m in $FICHIERS_IGNORES) { if ($n -like $m) { return $true } }
  return $false
}
function IgnoreDossier([string]$n) {
  if ($n -like '.~sauv-*') { return $true }
  foreach ($m in $DOSSIERS_IGNORES) { if ($n -like $m) { return $true } }
  return $false
}
# Lien symbolique ou jonction (ignorés). Les dossiers OneDrive, qui portent aussi l'attribut « point d'analyse », ne sont pas des liens : ils sont bien parcourus.
function EstLien($info) {
  if (-not ($info.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return $false }
  try { $t = (Get-Item -LiteralPath $info.FullName -Force -ErrorAction Stop).LinkType } catch { return $false }
  return ($t -in 'SymbolicLink', 'Junction')
}

# ───────────────────────── Inventaire d'un dossier ─────────────────────────
# Liste tous les fichiers d'un dossier avec leur taille et leur date de modification, sans ouvrir leur contenu. Résultat :
#   F  chemin relatif → [taille, date en secondes]
#   D  liste des sous-dossiers · L nombre de liens ignorés · E éléments illisibles
# Avancement d'une lecture : pendant l'analyse, une ligne qui tourne (fichiers lus et temps écoulé depuis le début de l'analyse) ; pendant la vérification, la barre de progression.
function Avancement([long]$n, [string]$libelle) {
  if ($script:Unite -ne 'analyse') { Barre $n $libelle; return }
  $t = $script:TE.Elapsed.TotalSeconds
  if ($t - $script:DERNIER -lt 0.25) { return }   # pas plus de 4 affichages par seconde
  $script:DERNIER = $t
  [Console]::Write("`r" + "  $libelle : $(Nombre ($script:LusAvant + $n)) fichiers lus · $(Chrono $t)".PadRight(70))
}
function Inventaire([string]$racine, [string]$excl, [string]$suivi = '') {   # suivi : libellé de l'avancement (analyse ou vérification)
  # Attention : PowerShell ne distingue pas $F et $f ; d'où des noms de variables bien distincts.
  $listeF = [Collections.Generic.Dictionary[string, long[]]]::new($CMP)
  $listeD = [Collections.Generic.List[string]]::new()
  $illisibles = [Collections.Generic.List[string]]::new()
  $liens = 0; $listeL = [Collections.Generic.List[string]]::new()
  $exclus = [Collections.Generic.HashSet[string]]::new($CMP)
  foreach ($x in ($excl -split ';')) {
    $x = $x.Trim().Trim('\', '/')
    if ($x) { [void]$exclus.Add(($x -replace '[\\/]', $DS)) }
  }
  $pile = [Collections.Generic.Stack[object]]::new()
  $pile.Push(@([IO.DirectoryInfo]::new($racine), ''))
  while ($pile.Count -gt 0) {
    $x = $pile.Pop(); $di = $x[0]; $rel = $x[1]
    try { $sous = @($di.EnumerateDirectories()) } catch { $illisibles.Add($(if ($rel) { $rel } else { '.' }) + ' : ' + (MsgErr $_)); continue }
    foreach ($sd in $sous) {
      $r = if ($rel) { $rel + $DS + $sd.Name } else { $sd.Name }
      if ((IgnoreDossier $sd.Name) -or $exclus.Contains($r)) { continue }
      if (EstLien $sd) { $liens++; $listeL.Add($r); continue }
      $listeD.Add($r); $pile.Push(@($sd, $r))
    }
    try { $fichiers = @($di.EnumerateFiles()) } catch { $illisibles.Add($(if ($rel) { $rel } else { '.' }) + ' : ' + (MsgErr $_)); continue }
    foreach ($fi in $fichiers) {
      if (IgnoreFichier $fi.Name) { continue }
      $r = if ($rel) { $rel + $DS + $fi.Name } else { $fi.Name }
      if (EstLien $fi) { $liens++; $listeL.Add($r); continue }
      try { $listeF[$r] = [long[]]@($fi.Length, (Secondes $fi.LastWriteTimeUtc)) } catch { $illisibles.Add("$r : $(MsgErr $_)") }
      if ($suivi -and ($listeF.Count % 100) -eq 0) { Avancement $listeF.Count $suivi }
    }
  }
  return @{ F = $listeF; D = $listeD; L = $liens; LP = $listeL; E = $illisibles }
}

# ─────────────────── Comparaison source / sauvegarde ───────────────────
# Compare les deux inventaires et produit le « plan » : une ligne par action à faire.
#   A  nouveau fichier, à copier
#   M  fichier modifié (taille ou date différente), à recopier ; l'ancienne version va à la corbeille
#   C  fichier déplacé ou renommé : on le déplace sur le disque, sans le recopier
#   D  fichier supprimé de la source : il va à la corbeille
#   R  dossier à créer · X dossier à retirer (dossiers vides compris)
# Les dates sont comparées à 2 secondes près (les disques FAT ou exFAT arrondissent les dates).
#
# Comment un déplacement est reconnu : un fichier a disparu d'un endroit de la sauvegarde et un fichier de même taille et de même date est apparu ailleurs dans la source.
#   1. on associe d'abord ceux qui ont aussi le même nom (cas d'un dossier renommé ou déplacé) ;
#   2. puis ceux qui sont seuls dans leur cas (cas d'un fichier renommé) ;
#   3. s'il reste plusieurs candidats possibles, on ne devine pas : le fichier sera recopié.
# Ces déplacements présumés sont ensuite confirmés par leur contenu (VerifierDeplacements).
function Ligne($t, $sz, $mt, $osz, $omt, $p, $p2) {
  [pscustomobject]@{ T = $t; Sz = [long]$sz; Mt = [long]$mt; OSz = [long]$osz; OMt = [long]$omt; P = $p; P2 = $p2 }
}
function Comparer($S, $Dst) {
  $plan = [Collections.Generic.List[object]]::new()
  $vu = [Collections.Generic.HashSet[string]]::new($CMP)
  $A = [Collections.Generic.List[object]]::new()
  $id = 0; $ns = 0
  foreach ($kv in $S.F.GetEnumerator()) {
    $ns++; $p = $kv.Key; $v = $kv.Value; $dv = $null
    if ($Dst.F.TryGetValue($p, [ref]$dv)) {
      [void]$vu.Add($p)
      if ($dv[0] -ne $v[0] -or [math]::Abs($dv[1] - $v[1]) -gt 2) { $plan.Add((Ligne 'M' $v[0] $v[1] $dv[0] $dv[1] $p '')) } else { $id++ }
    } else { $A.Add(@($v[0], $v[1], $p)) }
  }
  # Fichiers présents seulement dans la sauvegarde, indexés par taille + date
  $Z = [Collections.Generic.List[object]]::new(); $idx = @{}
  foreach ($kv in $Dst.F.GetEnumerator()) {
    if ($vu.Contains($kv.Key)) { continue }
    $Z.Add(@($kv.Value[0], $kv.Value[1], $kv.Key))
    if ($kv.Value[0] -gt 0) {
      $k = "$($kv.Value[0])|$($kv.Value[1])"
      if (-not $idx.ContainsKey($k)) { $idx[$k] = [Collections.Generic.List[int]]::new() }
      $idx[$k].Add($Z.Count - 1)
    }
  }
  $pris = New-Object bool[] ($Z.Count + 1); $dep = @{}
  # Étape 1 : même taille, même date et même nom de fichier
  for ($i = 0; $i -lt $A.Count; $i++) {
    if ($A[$i][0] -eq 0) { continue }
    $k = "$($A[$i][0])|$($A[$i][1])"; if (-not $idx.ContainsKey($k)) { continue }
    $b = NomSeul $A[$i][2]
    foreach ($d in $idx[$k]) {
      if (-not $pris[$d] -and $CMP.Equals((NomSeul $Z[$d][2]), $b)) { $pris[$d] = $true; $dep[$i] = $d; break }
    }
  }
  # Étape 2 : même taille et même date, et un seul candidat de chaque côté
  $ra = @{}; $rd = @{}; $dern = @{}
  for ($i = 0; $i -lt $A.Count; $i++) {
    if ($dep.ContainsKey($i) -or $A[$i][0] -eq 0) { continue }
    $k = "$($A[$i][0])|$($A[$i][1])"; if ($idx.ContainsKey($k)) { $ra[$k] = 1 + [int]$ra[$k] }
  }
  foreach ($k in $idx.Keys) { foreach ($d in $idx[$k]) { if (-not $pris[$d]) { $rd[$k] = 1 + [int]$rd[$k]; $dern[$k] = $d } } }
  for ($i = 0; $i -lt $A.Count; $i++) {
    if ($dep.ContainsKey($i) -or $A[$i][0] -eq 0) { continue }
    $k = "$($A[$i][0])|$($A[$i][1])"
    if ($ra[$k] -eq 1 -and $rd[$k] -eq 1) { $pris[$dern[$k]] = $true; $dep[$i] = $dern[$k] }
  }
  # Plan
  for ($i = 0; $i -lt $A.Count; $i++) {
    if ($dep.ContainsKey($i)) { $plan.Add((Ligne 'C' $A[$i][0] $A[$i][1] 0 0 $A[$i][2] $Z[$dep[$i]][2])) }
    else { $plan.Add((Ligne 'A' $A[$i][0] $A[$i][1] 0 0 $A[$i][2] '')) }
  }
  for ($d = 0; $d -lt $Z.Count; $d++) { if (-not $pris[$d]) { $plan.Add((Ligne 'D' $Z[$d][0] $Z[$d][1] 0 0 $Z[$d][2] '')) } }
  # Dossiers : à créer s'ils n'existent que dans la source, à retirer s'ils n'existent que sur le disque
  $sd = [Collections.Generic.HashSet[string]]::new([string[]]$S.D, $CMP)
  $dd = [Collections.Generic.HashSet[string]]::new([string[]]$Dst.D, $CMP)
  foreach ($x in $S.D) { if (-not $dd.Contains($x)) { $plan.Add((Ligne 'R' 0 0 0 0 $x '')) } }
  foreach ($x in $Dst.D) { if (-not $sd.Contains($x)) { $plan.Add((Ligne 'X' 0 0 0 0 $x '')) } }
  return @{ Plan = $plan; Id = $id; Ns = $ns; Nd = $Dst.F.Count }
}

# Confirme chaque déplacement présumé en comparant l'empreinte des deux fichiers.
# Si elles diffèrent, ce n'est pas le même fichier : il sera recopié, et l'ancien ira à la corbeille.
function VerifierDeplacements($plan, [string]$src, [string]$dst) {
  $total = @($plan | Where-Object { $_.T -eq 'C' }).Count
  if ($total -eq 0) { return , $plan }
  $res = [Collections.Generic.List[object]]::new(); $n = 0
  foreach ($e in $plan) {
    if ($e.T -ne 'C') { $res.Add($e); continue }
    $n++; if ($n % 20 -eq 0 -or $n -eq $total) { [Console]::Write("`r    Vérification des déplacements : $n / $total") }
    $h1 = Empreinte (Joindre $src $e.P) $e.Sz; $h2 = Empreinte (Joindre $dst $e.P2) $e.Sz
    if ($h1 -and $h1 -eq $h2) { $res.Add($e) }
    else { $res.Add((Ligne 'A' $e.Sz $e.Mt 0 0 $e.P '')); $res.Add((Ligne 'D' $e.Sz $e.Mt 0 0 $e.P2 '')) }
  }
  Ecrit ''
  return , $res
}

# ───────────────── Résumé (console) et rapport (HTML) ─────────────────
# Produit le résumé d'un dossier dans la console et sa section du rapport HTML : cartes de synthèse, barres de volume, dossiers les plus touchés, déplacements regroupés par dossier (avant → après), puis les listes détaillées (500 lignes au plus par catégorie, pour garder le rapport léger).
function Esc([string]$s) { [Net.WebUtility]::HtmlEncode($s) }
function Grp([string]$p) { $a = $p.Split($DS); if ($a.Count -eq 1) { return '(racine)' }; if ($a.Count -eq 2) { return $a[0] }; return $a[0] + $DS + $a[1] }
function Dn([string]$p) { $x = Parent $p; if (-not $x) { return '(racine)' }; return $x }
function LigneHtml($c1, $c2, $c3, $c4) {
  "<tr><td>$c1</td><td>$c2</td>" + $(if ($c3 -ne '') { "<td class=`"n`">$c3</td>" } else { '' }) + $(if ($c4 -ne '') { "<td class=`"n`">$c4</td>" } else { '' }) + '</tr>'
}
function Pct([double]$v, [double]$max) { $w = 0; if ($max -gt 0) { $w = [int][math]::Floor($v * 100 / $max + 0.5) }; if ($v -gt 0 -and $w -lt 1) { $w = 1 }; return $w }

function Resumer([int]$i, $plan, [long]$ID) {
  $MAX = 500
  $tri = @($plan | Sort-Object @{ Expression = { $_.T } }, @{ Expression = { $_.Sz }; Descending = $true })
  $c = @{ A = 0; M = 0; C = 0; D = 0; R = 0; X = 0 }; $b = @{ A = [long]0; M = [long]0; Mo = [long]0; C = [long]0; D = [long]0 }
  $plus = @{}; $moins = @{}; $mv = [ordered]@{}; $mvb = @{}; $mvf = @{}; $mvt = @{}
  $rA = [Text.StringBuilder]::new(); $rM = [Text.StringBuilder]::new(); $rC = [Text.StringBuilder]::new(); $rD = [Text.StringBuilder]::new()
  $lR = [Text.StringBuilder]::new(); $lX = [Text.StringBuilder]::new()
  foreach ($e in $tri) {
    $c[$e.T]++
    switch ($e.T) {
      'A' { $b.A += $e.Sz; $g = Grp $e.P; $plus[$g] = [long]$plus[$g] + $e.Sz; $moins[$g] = [long]$moins[$g]
            if ($c.A -le $MAX) { [void]$rA.Append((LigneHtml (Esc $e.P) (DateLisible $e.Mt) (Taille $e.Sz) '')) } }
      'M' { $b.M += $e.Sz; $b.Mo += $e.OSz; $g = Grp $e.P; $plus[$g] = [long]$plus[$g] + $e.Sz; $moins[$g] = [long]$moins[$g] + $e.OSz
            if ($c.M -le $MAX) { [void]$rM.Append((LigneHtml (Esc $e.P) "$(DateLisible $e.OMt) → $(DateLisible $e.Mt)" "$(Taille $e.OSz) → $(Taille $e.Sz)" '')) } }
      'C' { $b.C += $e.Sz; $k = (Dn $e.P2) + '|' + (Dn $e.P)
            if (-not $mv.Contains($k)) { $mv[$k] = 0; $mvb[$k] = [long]0; $mvf[$k] = Dn $e.P2; $mvt[$k] = Dn $e.P }
            $mv[$k]++; $mvb[$k] += $e.Sz
            if ($c.C -le $MAX) { [void]$rC.Append((LigneHtml (Esc $e.P2) (Esc $e.P) (Taille $e.Sz) '')) } }
      'D' { $b.D += $e.Sz; $g = Grp $e.P; $moins[$g] = [long]$moins[$g] + $e.Sz; $plus[$g] = [long]$plus[$g]
            if ($c.D -le $MAX) { [void]$rD.Append((LigneHtml (Esc $e.P) (DateLisible $e.Mt) (Taille $e.Sz) '')) } }
      'R' { if ($c.R -le 100) { [void]$lR.Append("<li>$(Esc $e.P)</li>") } }
      'X' { if ($c.X -le 100) { [void]$lX.Append("<li>$(Esc $e.P)</li>") } }
    }
  }
  $stats = @{ nA = $c.A; bA = $b.A; nM = $c.M; bM = $b.M; bMo = $b.Mo; nC = $c.C; bC = $b.C; nD = $c.D; bD = $b.D; nR = $c.R; nX = $c.X }
  $groupes = @($plus.Keys | Sort-Object @{ Expression = { $plus[$_] + $moins[$_] }; Descending = $true } | Select-Object -First 10)
  $depl = @($mv.Keys | Sort-Object @{ Expression = { $mv[$_] }; Descending = $true } | Select-Object -First 15)
  $rien = ($c.A + $c.M + $c.C + $c.D + $c.R + $c.X) -eq 0

  # Résumé dans la console
  if ($rien) { Ecrit "    Aucun changement : $(Nombre $ID) fichier(s) déjà à jour" }
  else {
    Ecrit ('    + {0,-8} nouveaux     {1,10}' -f $c.A, (Taille $b.A))
    Ecrit ('    ~ {0,-8} modifiés     {1,10}  (ancienne version → corbeille)' -f $c.M, (Taille $b.M))
    Ecrit ('    → {0,-8} déplacés     {1,10}  (sans recopie)' -f $c.C, (Taille $b.C))
    Ecrit ('    − {0,-8} supprimés    {1,10}  (→ corbeille)' -f $c.D, (Taille $b.D))
    Ecrit ('    = {0,-8} inchangés' -f $ID)
    if ($c.R + $c.X -gt 0) { Ecrit "    Dossiers : $($c.R) créé(s), $($c.X) retiré(s)" }
    if ($groupes.Count) { Ecrit ('    Plus touchés : ' + (($groupes | Select-Object -First 3 | ForEach-Object { "$_ (+$(Taille $plus[$_]) / −$(Taille $moins[$_]))" }) -join ', ')) }
    if ($depl.Count) {
      Ecrit '    Déplacements :'
      foreach ($dk in ($depl | Select-Object -First 5)) { Ecrit "      $($mvf[$dk]) → $($mvt[$dk]) ($($mv[$dk]))" }
      if ($depl.Count -gt 5) { Ecrit "      … et $($depl.Count - 5) autre(s) : voir le rapport détaillé" }
    }
  }

  # Section du rapport HTML
  $h = [Text.StringBuilder]::new()
  [void]$h.Append("<section><h2>$(Esc $NOMS[$i])</h2><p class=`"chemin`">$(Esc $SOURCES[$i]) → $(Esc (Joindre $DISQUE $DESTINATIONS[$i]))")
  if ($EXCLUSIONS[$i]) { [void]$h.Append(" · exclus : $(Esc $EXCLUSIONS[$i])") }
  [void]$h.Append('</p>')
  if ($rien) { [void]$h.Append("<p class=`"rien`">Aucun changement : $ID fichiers déjà à jour.</p></section>"); return @{ Stats = $stats; Html = $h.ToString() } }
  [void]$h.Append('<div class="cartes">')
  [void]$h.Append("<div class=`"carte a`"><b>$($c.A)</b><span>Nouveaux</span><i>$(Taille $b.A)</i></div>")
  [void]$h.Append("<div class=`"carte m`"><b>$($c.M)</b><span>Modifiés</span><i>$(Taille $b.M)</i></div>")
  [void]$h.Append("<div class=`"carte c`"><b>$($c.C)</b><span>Déplacés / renommés</span><i>$(Taille $b.C) sans recopie</i></div>")
  [void]$h.Append("<div class=`"carte d`"><b>$($c.D)</b><span>Supprimés</span><i>$(Taille $b.D) → corbeille</i></div>")
  [void]$h.Append("<div class=`"carte i`"><b>$ID</b><span>Inchangés</span><i>&nbsp;</i></div></div>")
  $mx = [math]::Max([math]::Max($b.A + $b.M, $b.C), $b.D + $b.Mo)
  [void]$h.Append('<h3>Volume</h3><div class="vol">')
  [void]$h.Append("<div><span>Copié sur le disque</span><em class=`"a`" style=`"width:$(Pct ($b.A + $b.M) $mx)%`"></em><i>$(Taille ($b.A + $b.M))</i></div>")
  [void]$h.Append("<div><span>Déplacé sur le disque</span><em class=`"c`" style=`"width:$(Pct $b.C $mx)%`"></em><i>$(Taille $b.C)</i></div>")
  [void]$h.Append("<div><span>Mis à la corbeille</span><em class=`"d`" style=`"width:$(Pct ($b.D + $b.Mo) $mx)%`"></em><i>$(Taille ($b.D + $b.Mo))</i></div></div>")
  if ($groupes.Count) {
    $gm = 0; foreach ($g in $groupes) { $gm = [math]::Max($gm, [math]::Max($plus[$g], $moins[$g])) }
    [void]$h.Append('<h3>Dossiers les plus touchés</h3><table class="grp"><tr><th>Dossier</th><th>Ajouté</th><th>Retiré</th></tr>')
    foreach ($g in $groupes) {
      [void]$h.Append("<tr><td>$(Esc $g)</td><td><em class=`"a`" style=`"width:$(Pct $plus[$g] $gm)%`"></em> $(Taille $plus[$g])</td><td><em class=`"d`" style=`"width:$(Pct $moins[$g] $gm)%`"></em> $(Taille $moins[$g])</td></tr>")
    }
    [void]$h.Append('</table>')
  }
  if ($depl.Count) {
    [void]$h.Append('<h3>Déplacements et renommages</h3><table><tr><th>Avant</th><th>Après</th><th class="n">Fichiers</th><th class="n">Taille</th></tr>')
    foreach ($k in $depl) { [void]$h.Append((LigneHtml (Esc $mvf[$k]) (Esc $mvt[$k]) $mv[$k] (Taille $mvb[$k]))) }
    if ($mv.Count -gt 15) { [void]$h.Append("<tr><td colspan=`"4`" class=`"plus`">… et $($mv.Count - 15) autres groupes (liste complète ci-dessous)</td></tr>") }
    [void]$h.Append('</table>')
  }
  $suite = { param($n) if ($n -gt $MAX) { "<tr><td colspan=`"3`" class=`"plus`">… et $($n - $MAX) autres</td></tr>" } else { '' } }
  if ($c.A) { [void]$h.Append("<details><summary>Nouveaux ($($c.A))</summary><table><tr><th>Fichier</th><th>Date</th><th class=`"n`">Taille</th></tr>$rA$(& $suite $c.A)</table></details>") }
  if ($c.M) { [void]$h.Append("<details><summary>Modifiés ($($c.M))</summary><table><tr><th>Fichier</th><th>Date avant → après</th><th class=`"n`">Taille avant → après</th></tr>$rM$(& $suite $c.M)</table></details>") }
  if ($c.C) { [void]$h.Append("<details><summary>Déplacés ou renommés ($($c.C))</summary><table><tr><th>Avant</th><th>Après</th><th class=`"n`">Taille</th></tr>$rC$(& $suite $c.C)</table></details>") }
  if ($c.D) { [void]$h.Append("<details><summary>Supprimés ($($c.D))</summary><table><tr><th>Fichier</th><th>Date</th><th class=`"n`">Taille</th></tr>$rD$(& $suite $c.D)</table></details>") }
  if ($c.R) { [void]$h.Append("<details><summary>Dossiers créés ($($c.R))</summary><ul>$lR$(if ($c.R -gt 100) { '<li>…</li>' })</ul></details>") }
  if ($c.X) { [void]$h.Append("<details><summary>Dossiers retirés ($($c.X))</summary><ul>$lX$(if ($c.X -gt 100) { '<li>…</li>' })</ul></details>") }
  [void]$h.Append('</section>')
  return @{ Stats = $stats; Html = $h.ToString() }
}

# Début du rapport HTML : styles (clair et sombre automatiques), sans aucune ressource externe.
$ENTETE_HTML = @'
<!doctype html><html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Analyse de sauvegarde</title><style>
:root{--fond:#fafaf8;--carte:#fff;--texte:#1d1d1b;--doux:#6b6b66;--bord:#e4e3de;--a:#1d9e75;--m:#ba7517;--c:#534ab7;--d:#d85a30;--i:#888780}
@media (prefers-color-scheme:dark){:root{--fond:#1a1a19;--carte:#242423;--texte:#ecebe6;--doux:#a3a29c;--bord:#3a3a37;--a:#5dcaa5;--m:#ef9f27;--c:#afa9ec;--d:#f0997b;--i:#b4b2a9}}
body{margin:0;padding:24px 16px 48px;background:var(--fond);color:var(--texte);font:15px/1.5 "Segoe UI",-apple-system,BlinkMacSystemFont,sans-serif}
main{max-width:1000px;margin:0 auto}h1{font-size:24px;font-weight:600;margin:0 0 4px}h2{font-size:19px;font-weight:600;margin:0 0 2px}
h3{font-size:14px;font-weight:600;margin:22px 0 8px;color:var(--doux);text-transform:none}.sous{color:var(--doux);margin:0 0 20px}
.total{display:flex;flex-wrap:wrap;gap:10px;margin:0 0 24px}.total div{background:var(--carte);border:1px solid var(--bord);border-radius:10px;padding:10px 14px}
.total b{display:block;font-size:18px}.total span{color:var(--doux);font-size:13px}
section{background:var(--carte);border:1px solid var(--bord);border-radius:14px;padding:20px;margin:0 0 20px}
.chemin{color:var(--doux);font-size:13px;margin:0 0 14px;word-break:break-all}.rien{color:var(--doux)}
.cartes{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:10px}
.carte{border-radius:10px;padding:10px 12px;border:1px solid var(--bord);border-top:4px solid var(--i)}
.carte b{display:block;font-size:22px}.carte span{display:block;font-size:13px}.carte i{font-style:normal;color:var(--doux);font-size:12px}
.carte.a{border-top-color:var(--a)}.carte.m{border-top-color:var(--m)}.carte.c{border-top-color:var(--c)}.carte.d{border-top-color:var(--d)}
.vol div{display:grid;grid-template-columns:170px 1fr 80px;align-items:center;gap:10px;margin:4px 0;font-size:13px}
em{display:inline-block;height:10px;border-radius:5px;vertical-align:middle;min-width:0}em.a{background:var(--a)}em.c{background:var(--c)}em.d{background:var(--d)}
.vol i{font-style:normal;text-align:right;color:var(--doux)}
table{width:100%;border-collapse:collapse;font-size:13px;margin:4px 0}th{text-align:left;font-weight:600;color:var(--doux);border-bottom:1px solid var(--bord);padding:6px 8px}
td{border-bottom:1px solid var(--bord);padding:5px 8px;word-break:break-word;vertical-align:top}.n{text-align:right;white-space:nowrap}
.grp td em{max-width:60%}.grp td:nth-child(2),.grp td:nth-child(3){width:30%;white-space:nowrap}
.plus{color:var(--doux);font-style:italic}details{margin:10px 0}summary{cursor:pointer;font-weight:600;font-size:14px;padding:6px 0}
ul{font-size:13px;margin:6px 0;padding-left:20px}.alerte{background:color-mix(in srgb,var(--d) 14%,transparent);border-radius:10px;padding:10px 14px;margin:0 0 16px}
</style></head><body><main>
'@

# ───────────────────── Copie avec barre de progression ─────────────────────
# Variables partagées par la barre : TOTAL (octets à copier), FAIT (octets déjà copiés), IC / NBC (numéro du fichier / nombre de fichiers), CHRONO (depuis le début de la copie).
$script:TOTAL = [long]0; $script:FAIT = [long]0; $script:IC = 0; $script:NBC = 0; $script:DEJA = [long]0; $script:DEJA_N = 0
$script:CHRONO = [Diagnostics.Stopwatch]::new(); $script:V_T = 0.0; $script:V_O = [long]0; $script:VITESSE = [long]0; $script:DERNIER = -1.0
try { $LARGEUR = [Console]::WindowWidth } catch { $LARGEUR = 0 }
if ($LARGEUR -lt 40) { $LARGEUR = 80 }

# Barre sur trois lignes, raccourcies à la largeur de la fenêtre :
#   1. barre, pourcentage, volume copié / total, vitesse actuelle ;
#   2. volume et nombre de fichiers restants, temps restant estimé (d'après la vitesse moyenne) ;
#   3. le chemin du fichier en cours, sur toute la largeur (raccourci par le début s'il est trop long, pour garder le nom du fichier).
# Le curseur est masqué pendant la copie. Sans nom, la barre est terminée : les lignes 2 et 3 sont effacées et le curseur, de nouveau visible, reste au début de la 2e.
$script:EnBarre = $false; $script:Unite = ''; $script:LusAvant = 0
function Barre([long]$encours, [string]$nom, [switch]$force) {
  $now = $script:CHRONO.Elapsed.TotalSeconds
  if (-not $force -and $now - $script:DERNIER -lt 0.25) { return }   # pas plus de 4 affichages par seconde
  $script:DERNIER = $now
  $cur = $script:FAIT + $encours; $pct = 0
  if ($script:TOTAL -gt 0) { $pct = [int][math]::Min(100, [math]::Floor($cur * 100 / $script:TOTAL)) }
  $w = 20; $n = [int][math]::Floor($pct * $w / 100)
  if ($now - $script:V_T -ge 2) { $script:VITESSE = [long](($cur - $script:V_O) / ($now - $script:V_T)); $script:V_T = $now; $script:V_O = $cur }
  $copie = $cur - $script:DEJA; $faits = $script:IC - 1 - $script:DEJA_N; $restants = $script:NBC - $script:IC + 1; $rest = [math]::Max([long]0, $script:TOTAL - $cur)
  $texte = "[" + ('█' * $n) + ('░' * ($w - $n)) + "] $pct % • "
  if ($script:Unite -eq 'fichiers') {   # vérification : avancement en nombre de fichiers lus
    $texte += "$cur / $($script:TOTAL) fichiers"; if ($script:VITESSE -gt 0) { $texte += " • $($script:VITESSE) fichiers/s" }
    $reste = "Reste $rest fichiers • Temps restant : "
  } else {
    $texte += "$(Taille $cur) / $(Taille $script:TOTAL)"; if ($script:VITESSE -gt 0) { $texte += " • $(Taille $script:VITESSE)/s" }
    $reste = "Reste $(Taille $rest) • $restants fichier(s) • Temps restant : "
  }
  if ($copie -gt 0 -and $now -gt 3) {
    $eta = $rest * $now / $copie
    # Beaucoup de petits fichiers : chaque fichier a un coût fixe, et l'estimation d'après le nombre de fichiers restants est alors la plus juste. On garde la plus longue des deux.
    if ($faits -gt 0 -and $restants * $now / $faits -gt $eta) { $eta = $restants * $now / $faits }
    $reste += "~$(Duree $eta)"
  } else { $reste += 'calcul…' }
  try { $l = [Console]::WindowWidth } catch { $l = 0 }   # relue à chaque fois : la fenêtre peut être redimensionnée pendant la copie
  if ($l -lt 40) { $l = $LARGEUR }
  if ($texte.Length -ge $l) { $texte = $texte.Substring(0, $l - 1) }
  if ($reste.Length -ge $l) { $reste = $reste.Substring(0, $l - 1) }
  $nom = Propre $nom; $place = $l - 1
  if ($nom.Length -gt $place) { $nom = '…' + $nom.Substring($nom.Length - ($place - 1)) }
  try { [Console]::CursorVisible = $false } catch {}
  if ($nom) {
    [Console]::Write("`r" + $texte.PadRight($l - 1) + "`n" + $reste.PadRight($l - 1) + "`n" + $nom.PadRight($l - 1) + "`r")
    try { [Console]::SetCursorPosition(0, [Console]::CursorTop - 2) } catch {}   # retour au début de la 1re ligne
    $script:EnBarre = $true
  } else {
    [Console]::Write("`r" + $texte.PadRight($l - 1) + "`n" + ''.PadRight($l - 1) + "`n" + ''.PadRight($l - 1) + "`r")
    try { [Console]::SetCursorPosition(0, [Console]::CursorTop - 1) } catch {}   # début de la 2e ligne
    try { [Console]::CursorVisible = $true } catch {}
    $script:EnBarre = $false
  }
}

# Copie un fichier en conservant sa date (indispensable pour la comparaison suivante).
# Les gros fichiers (plus de 50 Mo) sont copiés par morceaux, pour faire avancer la barre.
# En cas d'échec, le fichier incomplet est supprimé.
function CopierUn([string]$src, [string]$dst, [long]$sz, [string]$aff = '') {   # aff : chemin affiché sous la barre
  $script:FichierTmp = $dst
  try {
    SupprimerFichier $dst
    if ($sz -gt $GROS) {
      $in = [IO.File]::OpenRead($src); $out = [IO.File]::Create($dst)
      try {
        $buf = New-Object byte[] 4194304; $fait = [long]0; $nom = $aff; if (-not $nom) { $nom = [IO.Path]::GetFileName($src) }
        while (($n = $in.Read($buf, 0, $buf.Length)) -gt 0) { $out.Write($buf, 0, $n); $fait += $n; Barre $fait $nom }
      } finally { $in.Dispose(); $out.Dispose() }
    } else { [IO.File]::Copy($src, $dst, $true) }
    $fs = [IO.FileInfo]::new($src); $fd = [IO.FileInfo]::new($dst)
    if ($fd.Length -ne $fs.Length) { throw "taille différente après la copie" }
    $lecture = $fd.IsReadOnly; if ($lecture) { $fd.IsReadOnly = $false }
    $fd.LastWriteTimeUtc = $fs.LastWriteTimeUtc
    if ($lecture) { $fd.IsReadOnly = $true }
    $script:FichierTmp = $null
    return $true
  } catch {
    [void]$script:ERR_DETAIL.Add((MsgErr $_))
    SupprimerFichier $dst; $script:FichierTmp = $null
    return $false
  }
}

# ─────────────── Sauvegarde iPhone (étape facultative, à la fin) ───────────────
# iTunes (ou l'app Appareils Apple) enregistre la sauvegarde de chaque iPhone dans un dossier nommé d'après l'identifiant de l'appareil. Une sauvegarde iPhone n'a de valeur que complète :
# elle est donc toujours copiée en entier, d'abord sous un nom temporaire, puis renommée une fois vérifiée. Si le disque en contient déjà une, elle est d'abord mise à la corbeille.

# Lit une valeur simple dans un fichier .plist au format XML (vide si impossible).
function InfoPlist([string]$dossier, [string]$cle, [string]$fichier = 'Info.plist') {
  try {
    $t = [IO.File]::ReadAllText((Joindre $dossier $fichier))
    $m = [regex]::Match($t, '<key>' + [regex]::Escape($cle) + '</key>\s*<(?:string|date)>([^<]*)<')
    if ($m.Success) { return $m.Groups[1].Value }
    $m = [regex]::Match($t, '<key>' + [regex]::Escape($cle) + '</key>\s*<(true|false)\s*/>')
    if ($m.Success) { return $m.Groups[1].Value }
  } catch {}
  return ''
}
# Date d'une sauvegarde iPhone, en secondes : la « date de dernière sauvegarde » enregistrée lors de la sauvegarde, ou à défaut la date de modification de Info.plist.
function DateIphone([string]$dossier) {
  $iso = InfoPlist $dossier 'Last Backup Date'
  if ($iso) { try { return [long][DateTimeOffset]::Parse($iso, $INV).ToUnixTimeSeconds() } catch {} }
  $f = Joindre $dossier 'Info.plist'
  if ([IO.File]::Exists($f)) { return Secondes ([IO.File]::GetLastWriteTimeUtc($f)) }
  return Secondes ([IO.Directory]::GetLastWriteTimeUtc($dossier))
}
# Liste des fichiers d'un dossier : chemin relatif → [taille, date].
function ListeSimple([string]$racine) {
  $r = [Collections.Generic.Dictionary[string, long[]]]::new($CMP)
  if (-not [IO.Directory]::Exists($racine)) { return , $r }
  $base = (Norm $racine).Length + 1
  foreach ($f in ([IO.DirectoryInfo]::new($racine)).EnumerateFiles('*', [IO.SearchOption]::AllDirectories)) {
    if ($f.Name -eq '.DS_Store') { continue }
    $r[$f.FullName.Substring($base)] = [long[]]@($f.Length, (Secondes $f.LastWriteTimeUtc))
  }
  return , $r
}
function TailleDossier([string]$d) { $t = [long]0; foreach ($v in (ListeSimple $d).Values) { $t += $v[0] }; return $t }

# Copie complète d'un dossier avec la barre de progression.
# Reprise : si la cible contient déjà des fichiers (copie interrompue), ceux qui sont identiques (même taille, même date) ne sont pas recopiés, et ceux qui n'existent plus à la source sont retirés.
function CopierDossier([string]$src, [string]$dst) {
  $S = ListeSimple $src; $Dd = ListeSimple $dst
  $aCopier = [Collections.Generic.List[string]]::new()
  $script:TOTAL = [long]0; $script:FAIT = [long]0; $script:IC = 0; $script:NBC = $S.Count
  foreach ($kv in $S.GetEnumerator()) {
    $script:TOTAL += $kv.Value[0]; $dv = $null
    if ($Dd.TryGetValue($kv.Key, [ref]$dv) -and $dv[0] -eq $kv.Value[0] -and [math]::Abs($dv[1] - $kv.Value[1]) -le 2) { $script:FAIT += $kv.Value[0]; $script:IC++ }
    else { $aCopier.Add($kv.Key) }
  }
  foreach ($p in @($Dd.Keys)) { if (-not $S.ContainsKey($p)) { SupprimerFichier (Joindre $dst $p) } }
  foreach ($d in ([IO.DirectoryInfo]::new($src)).EnumerateDirectories('*', [IO.SearchOption]::AllDirectories)) {
    [void][IO.Directory]::CreateDirectory((Joindre $dst $d.FullName.Substring((Norm $src).Length + 1)))
  }
  if ($script:IC) { Ecrit "  Reprise : $(Nombre $script:IC) fichiers ($(Taille $script:FAIT)) déjà copiés ne seront pas recopiés." }
  $script:DEJA = $script:FAIT; $script:DEJA_N = $script:IC; $script:CHRONO.Restart(); $script:V_T = 0.0; $script:V_O = $script:FAIT; $script:VITESSE = 0; $script:DERNIER = -1.0
  foreach ($p in $aCopier) {
    $script:IC++; $sz = $S[$p][0]
    Barre 0 $p
    $cible = Joindre $dst $p
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($cible))
    if (-not (CopierUn (Joindre $src $p) $cible $sz $p)) { [void]$script:ERR_IPHONE.Add($p) }
    $script:FAIT += $sz
  }
  Barre 0 '' -force; $script:DEJA = [long]0; $script:DEJA_N = 0
}

function EtapeIphone {
  if (-not $IPHONE_SOURCE) { return 0 }
  Titre 'Sauvegarde iPhone'
  if (-not (Demander 'Copier aussi la sauvegarde iPhone sur le disque ?')) { return 0 }
  $source = $IPHONE_SOURCE
  if (-not [IO.Directory]::Exists($source) -and $env:APPDATA -and [IO.Directory]::Exists("$env:APPDATA\Apple Computer\MobileSync\Backup")) {
    $source = "$env:APPDATA\Apple Computer\MobileSync\Backup"
  }
  try { $appareils = @(([IO.DirectoryInfo]::new($source)).GetDirectories()) }
  catch { Erreur "Impossible de lire $source (dossier absent ou accès refusé)."; return 1 }
  if (-not $appareils.Count) { Ecrit "  Aucune sauvegarde iPhone trouvée dans $source."; return 0 }
  $cible = Joindre $DISQUE $IPHONE_DESTINATION; $code = 0
  foreach ($a in $appareils) {
    $nom = $a.Name; $ancien = Joindre $cible $nom; $corb = ''
    $app = InfoPlist $a.FullName 'Device Name'
    $chif = switch (InfoPlist $a.FullName 'IsEncrypted' 'Manifest.plist') { 'true' { 'chiffrée' } 'false' { 'non chiffrée' } default { '' } }
    Ecrit '  Calcul de la taille…' -n
    $tl = TailleDossier $a.FullName; $dl = DateIphone $a.FullName
    [Console]::Write("`r" + (' ' * 30) + "`r")
    Ecrit "  $nom$(if ($app) { "  ($app)" })"
    Ecrit "    Sur l'ordinateur : $(DateLisible $dl) · $(Taille $tl)$(if ($chif) { " · $chif" })"
    $td = [long]0
    if ([IO.Directory]::Exists($ancien)) {
      $td = TailleDossier $ancien; $dd = DateIphone $ancien
      Ecrit "    Sur le disque    : $(DateLisible $dd) · $(Taille $td)"
      if ($dl -gt $dd) { Ecrit "    La sauvegarde de l'ordinateur est plus récente." Green; $q = "Remplacer la sauvegarde du disque par celle de l'ordinateur ?" }
      elseif ($dl -eq $dd) { Ecrit '    La sauvegarde du disque est déjà à jour (même date).'; $q = 'La remplacer quand même ?' }
      else { Alerte "La sauvegarde du disque est plus récente que celle de l'ordinateur."; $q = "La remplacer quand même par celle de l'ordinateur, plus ancienne ?" }
    } elseif ([IO.Directory]::Exists((Joindre $cible ".~sauv-$nom"))) {
      Ecrit "    Sur le disque    : une copie interrompue ($(Taille (TailleDossier (Joindre $cible ".~sauv-$nom"))) déjà copiés)"
      $q = "Reprendre la copie là où elle s'est arrêtée ?"
    } else {
      Ecrit '    Sur le disque    : aucune sauvegarde de cet appareil'; $q = 'Copier cette sauvegarde sur le disque ?'
    }
    if (-not (Demander $q)) { continue }
    foreach ($x in $ancien, (Joindre $cible ".~sauv-$nom")) {
      if ([IO.Directory]::Exists($x) -and ([IO.File]::GetAttributes($x) -band [IO.FileAttributes]::ReparsePoint)) { Erreur "iPhone : un lien ou une jonction remplace la sauvegarde sur le disque. Par sécurité, rien n'a été fait."; $code = 1; $q = $null }
    }
    if ($null -eq $q) { continue }
    # Espace : l'ancienne sauvegarde reste sur le disque (dans la corbeille) jusqu'à la prochaine exécution. S'il manque de la place, on propose de la supprimer définitivement à la place.
    $libre = Libre $DISQUE; $mode = 'corbeille'
    if ($tl + 500000000 -gt $libre) {
      if ($td -gt 0 -and $tl + 500000000 -le $libre + $td) {
        Alerte "Pas assez de place pour garder l'ancienne sauvegarde dans la corbeille : $(Taille $tl) nécessaires, plus 500 Mo de marge ; $(Taille $libre) libres."
        if (-not (Demander "Supprimer définitivement l'ancienne sauvegarde du disque avant la copie ?")) { continue }
        $mode = 'suppression'
      } else { Erreur "Espace insuffisant : $(Taille $tl) nécessaires, plus 500 Mo de marge ; $(Taille $libre) libres sur le disque."; $code = 1; continue }
    }
    Gris "    Pendant la copie, ne lance pas de nouvelle sauvegarde de l'iPhone."
    # 1) L'ancienne sauvegarde du disque va à la corbeille, et on vérifie qu'elle y est bien.
    MarquePose 'iphone'   # retiré seulement quand la nouvelle copie est complète et vérifiée
    if ([IO.Directory]::Exists($ancien)) {
      if ($mode -eq 'corbeille') {
        if (-not [IO.File]::Exists((Joindre $CORBEILLE '_Journal.txt'))) { Journal 'Fichiers retirés de la sauvegarde (vidé à la prochaine exécution)' }
        $corb = Joindre (Joindre $CORBEILLE 'iPhone') $nom
        if ([IO.Directory]::Exists($corb)) { $corb += ' ' + (Get-Date -Format 'yyyyMMdd-HHmmss') }
        try { [void][IO.Directory]::CreateDirectory((Joindre $CORBEILLE 'iPhone')); [IO.Directory]::Move($ancien, $corb) } catch {}
        if (-not [IO.Directory]::Exists($ancien) -and [IO.Directory]::Exists($corb)) {
          Ok "Ancienne sauvegarde mise à la corbeille : $corb"
          Journal "ancienne sauvegarde iPhone ($(DateLisible $dd)) : iPhone$DS$(NomSeul $corb)"
        } else { Erreur "L'ancienne sauvegarde n'a pas pu être mise à la corbeille : rien d'autre n'a été fait."; $code = 1; continue }
      } else {
        if (Dans $ancien $cible) { SupprimerDossier $ancien }
        if ([IO.Directory]::Exists($ancien)) { Erreur "L'ancienne sauvegarde n'a pas pu être supprimée : rien d'autre n'a été fait."; $code = 1; continue }
        Ok 'Ancienne sauvegarde supprimée.'
      }
    }
    # 2) Copie complète sous un nom temporaire caché, puis 3) vérification et renommage.
    # Une copie partielle existante est gardée : CopierDossier la complète au lieu de tout recopier.
    $tmpd = Joindre $cible ".~sauv-$nom"
    if (ContientLien $tmpd) { Erreur "La copie interrompue contient un lien ou une jonction : par sécurité, elle n'est pas reprise. Supprime $tmpd puis relance."; $code = 1; continue }
    try { [void][IO.Directory]::CreateDirectory($tmpd) } catch { Erreur "Impossible de créer $tmpd"; $code = 1; continue }
    $fStatus = Joindre $a.FullName 'Status.plist'
    $avant = if ([IO.File]::Exists($fStatus)) { [IO.File]::GetLastWriteTimeUtc($fStatus) } else { $null }
    $script:ERR_IPHONE = [Collections.Generic.List[string]]::new()
    Titre "Copie de la sauvegarde iPhone $nom ($(Taille $tl))"
    $script:Etat = 'iphone'
    CopierDossier $a.FullName $tmpd
    Temps 'Temps de copie' $script:CHRONO
    $liste = ListeSimple $tmpd; $nbd = $liste.Count; $ocd = [long]0; foreach ($v in $liste.Values) { $ocd += $v[0] }
    $renomme = $false
    if ($script:ERR_IPHONE.Count -eq 0 -and $nbd -eq $script:NBC -and $ocd -eq $script:TOTAL) {
      try { [IO.Directory]::Move($tmpd, $ancien); $renomme = $true } catch {}
    }
    $script:Etat = ''
    if ($renomme) {
      Ok "Sauvegarde iPhone copiée : $(Nombre $nbd) fichiers, $(Taille $ocd) → $ancien"
      MarqueRetire 'iphone'
      if ($avant -and [IO.File]::GetLastWriteTimeUtc($fStatus) -ne $avant) { Alerte "La sauvegarde de l'ordinateur a changé pendant la copie : relance cette étape pour avoir la dernière version." }
    } else {
      Erreur "Copie incomplète ($(Nombre $nbd) fichiers sur $(Nombre $script:NBC), $(Taille $ocd) sur $(Taille $script:TOTAL))."
      Ecrit "  La copie partielle reste dans « $(NomSeul $tmpd) » (dossier caché) sur le disque$(if ($corb) { " ; l'ancienne sauvegarde est dans la corbeille" })."
      Ecrit "  Relance le script : la copie reprendra là où elle s'est arrêtée, et la corbeille ne sera pas vidée."
      if ($script:ERR_IPHONE.Count) { Gris "  Premier problème : $($script:ERR_IPHONE[0])" }
      $code = 1
    }
  }
  return $code
}

# ═══════════════════════════════ DÉBUT ═══════════════════════════════
if (-not $EstWindows) { Erreur 'Ce script est prévu pour Windows. Sous macOS ou Linux, utilise la version .sh correspondante.'; exit 1 }
if ($NP -lt 1 -or $SOURCES.Count -ne $NP -or $DESTINATIONS.Count -ne $NP -or $EXCLUSIONS.Count -ne $NP) {
  Erreur 'Configuration : NOMS, SOURCES, DESTINATIONS et EXCLUSIONS doivent avoir le même nombre d éléments.'; exit 1
}
if ($DISQUE -match '^[A-Za-z]:$') { $DISQUE += '\' }
$ACTIF = @(1) * $NP; $IDENT = @(0) * $NP
$script:ERR_DETAIL = [Collections.Generic.List[string]]::new(); $script:ERR_IPHONE = [Collections.Generic.List[string]]::new()
$script:FichierTmp = $null; $script:Etat = ''
$TMP = Joindre ([IO.Path]::GetTempPath()) ('sauvegarde-' + [IO.Path]::GetRandomFileName())
[void][IO.Directory]::CreateDirectory($TMP)

Ecrit "Sauvegarde vers disque chiffré  $(Get-Date -Format 'yyyy-MM-dd HH:mm')"

# Contrôle des chemins : le script ne doit écrire que sur le disque de sauvegarde, et deux dossiers de sauvegarde ne doivent jamais se chevaucher.
function Valider {
  $bon = $true
  $script:CORBEILLE = Joindre $DISQUE $CORBEILLE_NOM
  if (-not [IO.Path]::IsPathRooted($DISQUE) -or ($EstWindows -and $DISQUE -notmatch '^[A-Za-z]:\\')) { Erreur "Le disque doit être indiqué par sa lettre de lecteur, par exemple E:\ (actuel : $DISQUE)."; $bon = $false }
  if (-not $CORBEILLE_NOM -or $CORBEILLE_NOM -match '[\\/:]' -or $CORBEILLE_NOM -in '.', '..') { Erreur 'CORBEILLE_NOM doit être un simple nom de dossier.'; $bon = $false }
  if (("\$DISQUE\" -replace '/', '\') -like '*\..\*' -or ("\$DISQUE\" -replace '/', '\') -like '*\.\*') { Erreur "Le chemin du disque ne doit contenir ni « . » ni « .. » (actuel : $DISQUE)."; $bon = $false }
  for ($i = 0; $i -lt $NP; $i++) {
    # Les noms servent aussi de sous-dossiers dans la corbeille : un simple nom, sans \ / ni :.
    if (-not $NOMS[$i] -or $NOMS[$i] -match '[\\/:]' -or $NOMS[$i] -in '.', '..') { Erreur "NOMS : « $($NOMS[$i]) » doit être un simple nom, sans \ / ni :."; $bon = $false }
  }
  if (-not $bon) { return $false }
  for ($i = 0; $i -lt $NP; $i++) {
    $d = Joindre $DISQUE $DESTINATIONS[$i]
    if (-not $DESTINATIONS[$i] -or [IO.Path]::IsPathRooted($DESTINATIONS[$i]) -or $DESTINATIONS[$i].Contains(':') -or ("\$($DESTINATIONS[$i])\" -replace '/', '\') -like '*\..\*' -or ("\$($DESTINATIONS[$i])\" -replace '/', '\') -like '*\.\*') {
      Erreur "$($NOMS[$i]) : destination « $($DESTINATIONS[$i]) » invalide (elle doit être relative au disque)."; $bon = $false; continue
    }
    if (-not [IO.Path]::IsPathRooted($SOURCES[$i])) { Erreur "$($NOMS[$i]) : la source doit être un chemin complet."; $bon = $false; continue }
    if (Dans $SOURCES[$i] $DISQUE) { Erreur "$($NOMS[$i]) : la source se trouve sur le disque de sauvegarde."; $bon = $false }
    if (Dans $DISQUE $SOURCES[$i]) { Erreur "$($NOMS[$i]) : le disque de sauvegarde se trouve dans la source."; $bon = $false }
    if ((Dans $d $script:CORBEILLE) -or (Dans $script:CORBEILLE $d)) { Erreur "$($NOMS[$i]) : la destination et la corbeille se chevauchent."; $bon = $false }
    for ($j = 0; $j -lt $NP; $j++) {
      if ($i -eq $j) { continue }
      if (Dans $d (Joindre $DISQUE $DESTINATIONS[$j])) { Erreur "Destinations imbriquées : $($NOMS[$i]) et $($NOMS[$j])."; $bon = $false }
      if ([IO.Path]::IsPathRooted($SOURCES[$j]) -and (Dans $SOURCES[$i] $SOURCES[$j])) { Alerte "$($NOMS[$i]) est dans $($NOMS[$j]) : ses fichiers seront sauvegardés deux fois." }
    }
  }
  if ($IPHONE_SOURCE) {
    $d = Joindre $DISQUE $IPHONE_DESTINATION
    if (-not $IPHONE_DESTINATION -or [IO.Path]::IsPathRooted($IPHONE_DESTINATION) -or $IPHONE_DESTINATION.Contains(':') -or ("\$IPHONE_DESTINATION\" -replace '/', '\') -like '*\..\*' -or ("\$IPHONE_DESTINATION\" -replace '/', '\') -like '*\.\*') {
      Erreur "iPhone : destination « $IPHONE_DESTINATION » invalide (elle doit être relative au disque)."; $bon = $false
    } else {
      if ((Dans $d $script:CORBEILLE) -or (Dans $script:CORBEILLE $d)) { Erreur 'iPhone : la destination et la corbeille se chevauchent.'; $bon = $false }
      for ($j = 0; $j -lt $NP; $j++) {
        $d2 = Joindre $DISQUE $DESTINATIONS[$j]
        if ((Dans $d $d2) -or (Dans $d2 $d)) { Erreur "iPhone : sa destination chevauche celle de $($NOMS[$j])."; $bon = $false }
      }
    }
  }
  return $bon
}

# Le disque doit être branché, accessible en écriture ; on vérifie s'il est chiffré (BitLocker).
function EtatDisque {
  while (-not (Present $DISQUE)) {
    Erreur "Disque de sauvegarde non branché ou verrouillé : $DISQUE"
    Ecrit 'Branche-le et déverrouille-le, puis Entrée (q = quitter) : ' -n
    if ((Lire).ToLower() -eq 'q') { exit 0 }
  }
  try { $t = Joindre $DISQUE ".~sauv-test-$PID"; [IO.File]::WriteAllText($t, ''); [IO.File]::Delete($t) }
  catch { Erreur "Le disque est en lecture seule ou inaccessible en écriture : $DISQUE"; exit 1 }
  $script:DISQUE_CHIFFRE = DisqueChiffre $DISQUE
  if ($EstWindows -and $env:SystemDrive -and (Dans $DISQUE "$env:SystemDrive\")) { Alerte "Le disque de sauvegarde est le disque système ($env:SystemDrive) : une sauvegarde doit être sur un autre disque." }
}

$CODE = 0
try {
  # ─────────────── Confirmation 1 : emplacements ───────────────
  # Affiche les emplacements. Si la réponse est non, chaque emplacement peut être changé pour cette fois (glisser un dossier, ou Entrée pour garder), puis on réaffiche.
  while ($true) {
    if (-not (Valider)) { exit 1 }
    EtatDisque
    # Liens et jonctions sur le disque de sauvegarde : refusés. Un lien planté sur le disque (par quelqu'un qui y a eu accès) pourrait sinon faire écrire, déplacer ou supprimer des fichiers ailleurs.
    $liensOk = $true
    for ($i = 0; $i -lt $NP; $i++) { if (-not (SansLien $DESTINATIONS[$i])) { Erreur "$($NOMS[$i]) : le chemin de destination passe par un lien ou une jonction sur le disque ($(Joindre $DISQUE $DESTINATIONS[$i]))."; $liensOk = $false } }
    if (-not (SansLien $CORBEILLE_NOM)) { Erreur "La corbeille est un lien ou une jonction : $($script:CORBEILLE)"; $liensOk = $false }
    if ($IPHONE_SOURCE -and -not (SansLien $IPHONE_DESTINATION)) { Erreur "iPhone : le chemin de destination passe par un lien ou une jonction ($(Joindre $DISQUE $IPHONE_DESTINATION))."; $liensOk = $false }
    if (-not $liensOk) { Ecrit '  Supprime ou renomme ce lien sur le disque, puis relance le script. Par sécurité, rien n''a été fait.'; exit 1 }
    Titre 'Confirmation 1/3 – Emplacements'
    if ($script:DISQUE_CHIFFRE -eq $true) { Ok "Disque : $DISQUE (chiffré, BitLocker)" }
    elseif ($script:DISQUE_CHIFFRE -eq $false) { Alerte "Disque : $DISQUE – BitLocker désactivé" }
    else { Alerte "Disque : $DISQUE – chiffrement BitLocker non confirmé" }
    for ($i = 0; $i -lt $NP; $i++) {
      Ecrit "  $($NOMS[$i])  $($SOURCES[$i])"
      Ecrit "      → $(Joindre $DISQUE $DESTINATIONS[$i])$(if ($EXCLUSIONS[$i]) { "   (exclus : $($EXCLUSIONS[$i]))" })"
    }
    if ($IPHONE_SOURCE) { Ecrit "  iPhone  $IPHONE_SOURCE  (proposé à la fin)"; Ecrit "      → $(Joindre $DISQUE $IPHONE_DESTINATION)" }
    Gris "  Corbeille : $($script:CORBEILLE)"
    if (Demander 'Ces emplacements sont-ils corrects ?') { break }
    Ecrit 'Glisse un dossier dans la fenêtre puis Entrée, ou Entrée seule pour garder la valeur entre crochets.'
    Gris '(Changements valables pour cette fois. Pour les rendre permanents, modifie la CONFIGURATION en haut du script.)'
    $v = LireChemin "Disque de sauvegarde [$DISQUE] :"; if ($v) { $DISQUE = $v; if ($DISQUE -match '^[A-Za-z]:$') { $DISQUE += '\' } }
    for ($i = 0; $i -lt $NP; $i++) {
      $v = LireChemin "$($NOMS[$i]) – source [$($SOURCES[$i])] :"; if ($v) { $SOURCES[$i] = $v }
      $v = LireChemin "$($NOMS[$i]) – destination [$(Joindre $DISQUE $DESTINATIONS[$i])] :"
      if ($v) {
        if (-not [IO.Path]::IsPathRooted($v)) { $DESTINATIONS[$i] = $v }
        elseif ((Dans $v $DISQUE) -and (Norm $v) -ne (Norm $DISQUE)) { $DESTINATIONS[$i] = (Norm $v).Substring((Norm $DISQUE).Length + 1) }
        else { Alerte "La destination doit se trouver sur le disque $DISQUE : valeur inchangée." }
      }
    }
    if ($IPHONE_SOURCE) {
      $v = LireChemin "iPhone – source [$IPHONE_SOURCE] :"; if ($v) { $IPHONE_SOURCE = $v }
      $v = LireChemin "iPhone – destination [$(Joindre $DISQUE $IPHONE_DESTINATION)] :"
      if ($v) {
        if (-not [IO.Path]::IsPathRooted($v)) { $IPHONE_DESTINATION = $v }
        elseif ((Dans $v $DISQUE) -and (Norm $v) -ne (Norm $DISQUE)) { $IPHONE_DESTINATION = (Norm $v).Substring((Norm $DISQUE).Length + 1) }
        else { Alerte "La destination doit se trouver sur le disque $DISQUE : valeur inchangée." }
      }
    }
  }
  if ($script:DISQUE_CHIFFRE -ne $true) {
    Alerte "Windows n'indique pas que ce disque est chiffré (BitLocker) : la sauvegarde contiendra des fichiers en clair, dont ceux du coffre s'il y en a un."
    if (-not (Demander 'Continuer quand même ?')) { exit 0 }
  }

  # ─────────────── Confirmation 2 : coffre Cryptomator ───────────────
  # Le coffre doit être monté (déverrouillé) et non vide. Sinon : attendre qu'il le soit, le laisser de côté pour cette fois (i), ou quitter (q).
  $k = [array]::IndexOf($NOMS, $COFFRE)
  if ($COFFRE -and $k -ge 0) {
    Titre "Confirmation 2/3 – Coffre Cryptomator « $COFFRE »"
    while ($true) {
      $v = $SOURCES[$k]
      if ((Present $v) -and (NonVide $v)) {
        Ok "Coffre déverrouillé détecté : $v ($(@([IO.Directory]::EnumerateFileSystemEntries($v)).Count) éléments à la racine)"
        if (Demander "C'est bien ton coffre « $COFFRE » déverrouillé ?") { break }
        Ecrit "Vérifie dans Cryptomator, puis Entrée pour revérifier (i = sauvegarder sans $COFFRE, q = quitter) : " -n
      } else {
        Alerte "Coffre « $COFFRE » non déverrouillé : rien n'est accessible dans $v."
        Ecrit "Déverrouille-le dans Cryptomator, puis Entrée (i = sauvegarder sans $COFFRE, q = quitter) : " -n
      }
      $r = (Lire).ToLower()
      if ($r -eq 'i') { $ACTIF[$k] = 0; Alerte "$COFFRE ne sera pas sauvegardé cette fois (sa sauvegarde existante n'est pas touchée)."; break }
      if ($r -eq 'q') { exit 0 }
    }
  } else {
    Titre 'Confirmation 2/3 – Coffre Cryptomator'; Ecrit '  Aucun coffre configuré (variable COFFRE).'
  }

  # ─────────────── Analyse ───────────────
  # Pour chaque dossier : inventaire de la source, inventaire de la sauvegarde, comparaison, confirmation des déplacements, puis contrôles (source vide, éléments illisibles, etc.).
  # L'ordinateur ne se met pas en veille tant que le script tourne.
  Titre 'Analyse des changements'
  $TE = [Diagnostics.Stopwatch]::StartNew(); $script:TE = $TE
  if ($EstWindows) { try {
    Add-Type -Namespace Sauvegarde -Name Veille -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint f);' -ErrorAction Stop
    [void][Sauvegarde.Veille]::SetThreadExecutionState([uint32]'0x80000001')   # ES_CONTINUOUS | ES_SYSTEM_REQUIRED
  } catch {} }
  $AVERT = [Collections.Generic.List[string]]::new()
  $PLANS = @($null) * $NP; $INV_S = @(0) * $NP; $INV_D = @($null) * $NP; $LIENS_D = @($null) * $NP
  for ($i = 0; $i -lt $NP; $i++) {
    if (-not $ACTIF[$i]) { continue }
    $src = $SOURCES[$i]; $dst = Joindre $DISQUE $DESTINATIONS[$i]
    if (-not [IO.Directory]::Exists($src)) { Erreur "$($NOMS[$i]) : source introuvable ou illisible ($src). Ce dossier est ignoré."; $ACTIF[$i] = 0; continue }
    $script:Unite = 'analyse'; $script:LusAvant = 0; $script:DERNIER = -1.0
    $S = Inventaire $src $EXCLUSIONS[$i] $NOMS[$i]
    $script:LusAvant = $S.F.Count
    if ([IO.Directory]::Exists($dst)) {
      $Dv = Inventaire $dst $EXCLUSIONS[$i] $NOMS[$i]
      # Liens et jonctions présents dans la sauvegarde (copiés autrefois par un autre outil, par exemple) : le script ne sauvegarde jamais les liens, ils n'ont donc rien à faire là. Ils sont retirés au lancement, avant toute autre opération, pour qu'aucune écriture ne puisse passer par eux. Un lien ne contient aucune donnée : sa cible est notée dans le journal de la corbeille.
      if ($Dv.L -gt 0) { $AVERT.Add("$($NOMS[$i]) : $(Nombre $Dv.L) lien(s) ou jonction(s) dans la sauvegarde, retiré(s) au lancement (par ex. $($Dv.LP[0])). Leur cible est notée dans le journal de la corbeille.") }
    }
    else { $Dv = @{ F = [Collections.Generic.Dictionary[string, long[]]]::new($CMP); D = [Collections.Generic.List[string]]::new(); L = 0; LP = [Collections.Generic.List[string]]::new(); E = [Collections.Generic.List[string]]::new() } }
    $LIENS_D[$i] = $Dv.LP
    [Console]::Write("`r" + "  $($NOMS[$i]) : comparaison des listes · $(Chrono $TE.Elapsed.TotalSeconds)".PadRight(70)); $script:Unite = ''
    $cmpR = Comparer $S $Dv
    $IDENT[$i] = $cmpR.Id
    [Console]::Write("`r" + "  $($NOMS[$i]) : $(Nombre $cmpR.Ns) fichier(s) à la source, $(Nombre $cmpR.Nd) dans la sauvegarde".PadRight(70) + "`n")
    $PLANS[$i] = VerifierDeplacements $cmpR.Plan $src $dst
    $INV_D[$i] = $cmpR.Nd; $INV_S[$i] = $cmpR.Ns
    if ($cmpR.Ns -eq 0 -and $cmpR.Nd -gt 0) {
      Erreur "$($NOMS[$i]) : la source est vide alors que la sauvegarde contient $($cmpR.Nd) fichiers. Ce dossier est ignoré par sécurité."
      $ACTIF[$i] = 0; continue
    }
    if ($S.E.Count) { $AVERT.Add("$($NOMS[$i]) : $($S.E.Count) élément(s) illisible(s) ignoré(s), par ex. $($S.E[0])") }
    if ($S.L) { $AVERT.Add("$($NOMS[$i]) : $($S.L) lien(s) symbolique(s) ou jonction(s) ignoré(s)") }
    foreach ($p in $S.F.Keys) {
      if ((NomSeul $p) -eq 'vault.cryptomator') {
        $AVERT.Add("$($NOMS[$i]) : un coffre Cryptomator chiffré sera copié tel quel ($(Parent $p)). Ajoute-le aux EXCLUSIONS si ce n'est pas voulu."); break
      }
    }
  }
  if (-not ($ACTIF -contains 1)) { Erreur 'Aucun dossier à sauvegarder.'; exit 1 }
  Temps "Temps d'analyse" $TE

  # ─────────────── Résumé, rapport et contrôles ───────────────
  # Résumé dans la console, rapport HTML, alerte en cas de nombreuses suppressions, et vérification de l'espace libre (en comptant la corbeille qui sera vidée).
  $TOTAL_COPIE = [long]0; $TOTAL_FICHIERS = 0; $TOTAL_CORB = [long]0; $TOTAL_CHANG = 0
  $SECTIONS = [Text.StringBuilder]::new()
  for ($i = 0; $i -lt $NP; $i++) {
    if (-not $ACTIF[$i]) { continue }
    Titre "$($NOMS[$i])  $($SOURCES[$i]) → $(Joindre $DISQUE $DESTINATIONS[$i])"
    $res = Resumer $i $PLANS[$i] $IDENT[$i]
    [void]$SECTIONS.Append($res.Html)
    $st = $res.Stats
    $TOTAL_COPIE += $st.bA + $st.bM; $TOTAL_FICHIERS += $st.nA + $st.nM; $TOTAL_CORB += $st.bD + $st.bMo
    $TOTAL_CHANG += $st.nA + $st.nM + $st.nC + $st.nD + $st.nR + $st.nX + $LIENS_D[$i].Count
    $nd = $INV_D[$i]
    if ($nd -ge 50 -and [math]::Floor($st.nD * 100 / $nd) -ge $SEUIL_ALERTE) {
      $AVERT.Add("$($NOMS[$i]) : $([math]::Floor($st.nD * 100 / $nd)) % des fichiers de la sauvegarde seraient retirés ($($st.nD) sur $nd). Vérifie que la source est complète.")
    }
  }

  $LIBRE = Libre $DISQUE
  $CORB_ACT = [long]0; $CORB_NB = 0
  if ([IO.Directory]::Exists($CORBEILLE)) {
    foreach ($f in ([IO.DirectoryInfo]::new($CORBEILLE)).EnumerateFiles('*', [IO.SearchOption]::AllDirectories)) {
      $CORB_ACT += $f.Length
      if ($f.Name -ne '_Journal.txt' -and $f.Name -notlike '.en_cours_*') { $CORB_NB++ }
    }
  }
  # Si une opération précédente a été interrompue, la corbeille ne sera pas vidée : sa place ne compte pas.
  $REPRISE = Interrompue; $CORB_LIBERE = $CORB_ACT
  if ($REPRISE) { $CORB_LIBERE = 0 }

  $RAPPORT = Joindre $TMP 'rapport.html'
  $html = [Text.StringBuilder]::new($ENTETE_HTML)
  [void]$html.Append("<h1>Analyse de sauvegarde</h1><p class=`"sous`">$(Get-Date -Format 'yyyy-MM-dd HH:mm') · $(Esc $DISQUE)</p><div class=`"total`">")
  [void]$html.Append("<div><b>$(Nombre $TOTAL_FICHIERS)</b><span>fichiers à copier</span></div><div><b>$(Taille $TOTAL_COPIE)</b><span>à copier</span></div>")
  [void]$html.Append("<div><b>$(Taille $TOTAL_CORB)</b><span>vers la corbeille</span></div><div><b>$(Taille $LIBRE)</b><span>libres sur le disque</span></div></div>")
  foreach ($a in $AVERT) { [void]$html.Append("<p class=`"alerte`">⚠️ $(Esc $a)</p>") }
  [void]$html.Append($SECTIONS.ToString())
  [void]$html.Append('<p class="sous">Rapport temporaire, supprimé à la fin du script.</p></main></body></html>')
  [IO.File]::WriteAllText($RAPPORT, $html.ToString(), [Text.UTF8Encoding]::new($false))

  foreach ($a in $AVERT) { Ecrit ''; Alerte $a }
  if ($TOTAL_CHANG -eq 0) {
    Ecrit ''; Ok 'Rien à sauvegarder : tout est déjà à jour.'
    MarqueRetire 'dossiers'   # une sauvegarde interrompue est donc terminée ; la corbeille sera vidée la prochaine fois
    $CODE = EtapeIphone; exit $CODE
  }
  if ($TOTAL_COPIE + 500000000 -gt $LIBRE + $CORB_LIBERE) {
    Ecrit ''; Erreur "Espace insuffisant : $(Taille $TOTAL_COPIE) à copier, plus 500 Mo de marge ; $(Taille ($LIBRE + $CORB_LIBERE)) disponibles."; exit 1
  }
  if ($EstWindows) {
    try { Invoke-Item -LiteralPath $RAPPORT -ErrorAction Stop; Ecrit ''; Gris '  Rapport détaillé ouvert dans ton navigateur (fichier temporaire, supprimé à la fin).' } catch {}
  } else { Ecrit ''; Gris "  Rapport détaillé : $RAPPORT (supprimé à la fin du script)" }

  # ─────────────── Confirmation 3 : lancement ───────────────
  # Seule la réponse « oui » lance la sauvegarde. Jusqu'ici, rien n'a été modifié.
  Titre 'Confirmation 3/3 – Lancement'
  Ecrit "  À copier : $(Nombre $TOTAL_FICHIERS) fichiers, $(Taille $TOTAL_COPIE) · espace libre : $(Taille $LIBRE)"
  if ($REPRISE) {
    Ecrit "  La sauvegarde précédente n'a pas été terminée : elle va être reprise là où elle s'est arrêtée." Yellow
    Ecrit "  La corbeille ($(Nombre $CORB_NB) fichiers, $(Taille $CORB_ACT)) est conservée cette fois, et complétée." Yellow
  } elseif ($CORB_NB -gt 0) {
    Ecrit "  La corbeille de la sauvegarde précédente ($(Nombre $CORB_NB) fichiers, $(Taille $CORB_ACT)) sera vidée définitivement." Yellow
  }
  Ecrit 'Tape oui pour lancer la sauvegarde (toute autre réponse annule) : ' -n
  if ((Lire).ToLower() -ne 'oui') { Ecrit "Sauvegarde des dossiers annulée : rien n'a été modifié."; $CODE = EtapeIphone; exit $CODE }

  # ═══════════════════════════════ EXÉCUTION ═══════════════════════════════
  # Ordre des opérations :
  #   0. vider la corbeille de la sauvegarde précédente ;
  #   1. mettre à la corbeille ce qui a été supprimé, et déplacer ce qui a été déplacé ;
  #   2. copier les fichiers nouveaux et modifiés (barre de progression) ;
  #   3. créer ou retirer les dossiers vides ;
  #   puis tout revérifier.
  $script:Etat = 'dossiers'
  $T0 = [Diagnostics.Stopwatch]::StartNew()
  $ERREURS = [Collections.Generic.List[string]]::new()
  $script:NB_CORB = 0; $NB_DEP = 0; $NB_COP = 0; $NB_LIENS = 0

  # 0) Corbeille précédente : vidée seulement maintenant, après la confirmation, et jamais après une opération interrompue (reprise).
  if ($REPRISE) {
    if (ContientLien $CORBEILLE) { Erreur "La corbeille contient un lien ou une jonction : par sécurité, rien n'a été fait. Vérifie $CORBEILLE."; exit 1 }
    Ecrit 'Reprise : la corbeille est conservée.'
    Journal "Reprise du $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
  } elseif ([IO.Directory]::Exists($CORBEILLE)) {
    Ecrit 'Vidage de la corbeille précédente…'; $TE = [Diagnostics.Stopwatch]::StartNew()
    if (-not (Dans $CORBEILLE $DISQUE) -or (Norm $CORBEILLE) -eq (Norm $DISQUE)) { Erreur "Chemin de corbeille inattendu : $CORBEILLE"; exit 1 }
    SupprimerDossier $CORBEILLE
    if ([IO.Directory]::Exists($CORBEILLE)) { Erreur "Impossible de vider la corbeille : $CORBEILLE"; exit 1 }
    Temps 'Temps de vidage' $TE
  }
  try { [void][IO.Directory]::CreateDirectory($CORBEILLE) } catch { Erreur "Impossible de créer la corbeille : $CORBEILLE"; exit 1 }
  if (-not $REPRISE) { [IO.File]::WriteAllText((Joindre $CORBEILLE '_Journal.txt'), "Sauvegarde du $(Get-Date -Format 'yyyy-MM-dd HH:mm') – fichiers retirés de la sauvegarde (vidé à la prochaine exécution)`r`n", [Text.Encoding]::UTF8) }
  MarquePose 'dossiers'   # retiré à la fin des copies ; s'il reste, la prochaine exécution sera une reprise

  # Déplace un fichier de la sauvegarde vers la corbeille, en gardant son arborescence, et l'inscrit dans _Journal.txt. Tout reste sur le même disque : c'est instantané.
  function VersCorbeille([string]$nom, [string]$racine, [string]$p, [string]$motif) {
    $cible = Joindre (Joindre $CORBEILLE $nom) $p
    try {
      [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($cible))
      if ([IO.File]::Exists($cible)) { $cible += '.' + (Get-Date -Format 'HHmmss') }
      [IO.File]::Move((Joindre $racine $p), $cible)
    } catch { return $false }
    Journal "$motif : $nom$DS$p"; $script:NB_CORB++
    return $true
  }

  # 1) Suppressions et déplacements (instantanés : tout reste sur le disque)
  #    Si un déplacement échoue, le fichier est simplement recopié depuis la source.
  $COPIES = [Collections.Generic.List[object]]::new(); $TE = [Diagnostics.Stopwatch]::StartNew()
  for ($i = 0; $i -lt $NP; $i++) {
    if (-not $ACTIF[$i]) { continue }
    $src = $SOURCES[$i]; $dst = Joindre $DISQUE $DESTINATIONS[$i]
    try { [void][IO.Directory]::CreateDirectory($dst) } catch { $ERREURS.Add("$($NOMS[$i]) : impossible de créer $dst"); $ACTIF[$i] = 0; continue }
    # Liens et jonctions de la sauvegarde retirés en premier (le lien seul, jamais sa cible).
    foreach ($p in $LIENS_D[$i]) {
      $x = Joindre $dst $p
      try {
        $it = Get-Item -LiteralPath $x -Force -ErrorAction Stop
        if (-not ($it.Attributes -band [IO.FileAttributes]::ReparsePoint)) { continue }
        $cibleLien = "$($it.Target)"
        $it.Delete()   # un lien vers un dossier est retiré sans que son contenu soit parcouru
        Journal "lien retiré : $($NOMS[$i])$DS$p → $cibleLien"; $NB_LIENS++
      } catch { $ERREURS.Add("$($NOMS[$i]) : impossible de retirer le lien $p") }
    }
    foreach ($f in ([IO.DirectoryInfo]::new($dst)).EnumerateFiles('.~sauv-*', [IO.SearchOption]::AllDirectories)) { SupprimerFichier $f.FullName }
    Ecrit "  $($NOMS[$i]) : suppressions et déplacements…" -n
    foreach ($e in $PLANS[$i]) {
      if ($e.T -eq 'D' -and -not (VersCorbeille $NOMS[$i] $dst $e.P 'supprimé')) { $ERREURS.Add("$($NOMS[$i]) : impossible de retirer $($e.P)") }
    }
    foreach ($e in $PLANS[$i]) {
      if ($e.T -eq 'C') {
        $fait = $false
        if (-not [IO.File]::Exists((Joindre $dst $e.P))) {
          try { [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName((Joindre $dst $e.P))); [IO.File]::Move((Joindre $dst $e.P2), (Joindre $dst $e.P)); $fait = $true } catch {}
        }
        if ($fait) { $NB_DEP++ }
        else {
          $COPIES.Add(@($i, 'A', $e.Sz, $e.P))
          if ([IO.File]::Exists((Joindre $dst $e.P2)) -and -not (VersCorbeille $NOMS[$i] $dst $e.P2 'déplacé (recopié)')) { $ERREURS.Add("$($NOMS[$i]) : impossible de retirer $($e.P2)") }
        }
      } elseif ($e.T -eq 'A' -or $e.T -eq 'M') { $COPIES.Add(@($i, $e.T, $e.Sz, $e.P)) }
    }
    [Console]::Write("`r" + "  $($NOMS[$i]) : suppressions et déplacements effectués".PadRight(60) + "`n")
  }
  Temps 'Temps des suppressions et déplacements' $TE

  # 2) Copies, avec barre de progression
  #    Chaque fichier est copié sous un nom temporaire caché (.~sauv-…), contrôlé (taille, date), puis renommé. Un fichier à moitié copié ne remplace donc jamais une bonne version.
  $script:TOTAL = [long]0; foreach ($c in $COPIES) { $script:TOTAL += $c[2] }
  $script:NBC = $COPIES.Count; $script:FAIT = [long]0; $script:IC = 0; $script:DEJA = [long]0; $script:DEJA_N = 0
  if ($script:NBC -gt 0) {
    Titre "Copie de $(Nombre $script:NBC) fichiers ($(Taille $script:TOTAL))"
    $script:CHRONO.Restart(); $script:V_T = 0.0; $script:V_O = [long]0; $script:VITESSE = 0; $script:DERNIER = -1.0
    foreach ($c in $COPIES) {
      $i = $c[0]; $sz = [long]$c[2]; $p = $c[3]; $script:IC++
      $src = $SOURCES[$i]; $dst = Joindre $DISQUE $DESTINATIONS[$i]
      Barre 0 "$($NOMS[$i])$DS$p"
      $final = Joindre $dst $p
      $tmpf = Joindre ([IO.Path]::GetDirectoryName($final)) ('.~sauv-' + (NomSeul $p))
      try { [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($final)) } catch { $ERREURS.Add("$($NOMS[$i]) : dossier impossible à créer pour $p"); $script:FAIT += $sz; continue }
      if (-not (CopierUn (Joindre $src $p) $tmpf $sz "$($NOMS[$i])$DS$p")) { $ERREURS.Add("$($NOMS[$i]) : copie impossible de $p") }
      else {
        if ([IO.File]::Exists($final) -and -not (VersCorbeille $NOMS[$i] $dst $p 'ancienne version')) {
          SupprimerFichier $tmpf; $ERREURS.Add("$($NOMS[$i]) : ancienne version impossible à retirer : $p"); $script:FAIT += $sz; continue
        }
        try { [IO.File]::Move($tmpf, $final); $NB_COP++ } catch { $ERREURS.Add("$($NOMS[$i]) : copie impossible de $p") }
      }
      $script:FAIT += $sz
    }
    Barre 0 '' -force
    Temps 'Temps de copie' $script:CHRONO
  }

  # 3) Dossiers vides : création et retrait (les plus profonds d'abord).
  #    Un dossier qui contient encore quelque chose n'est jamais supprimé : il est signalé.
  for ($i = 0; $i -lt $NP; $i++) {
    if (-not $ACTIF[$i]) { continue }
    $dst = Joindre $DISQUE $DESTINATIONS[$i]
    foreach ($e in $PLANS[$i]) { if ($e.T -eq 'R') { try { [void][IO.Directory]::CreateDirectory((Joindre $dst $e.P)) } catch {} } }
    $aRetirer = @($PLANS[$i] | Where-Object { $_.T -eq 'X' } | Sort-Object @{ Expression = { $_.P.Split($DS).Count }; Descending = $true })
    foreach ($e in $aRetirer) {
      $d = Joindre $dst $e.P
      if (-not [IO.Directory]::Exists($d)) { continue }
      foreach ($f in [IO.Directory]::GetFiles($d)) { if (IgnoreFichier ([IO.Path]::GetFileName($f))) { SupprimerFichier $f } }
      try { [IO.Directory]::Delete($d, $false) } catch { $ERREURS.Add("$($NOMS[$i]) : dossier non vide conservé : $($e.P)") }
    }
  }

  MarqueRetire 'dossiers'   # toutes les étapes de la sauvegarde des dossiers ont été parcourues
  $script:Etat = ''

  # ─────────────── Vérification finale ───────────────
  # Nouvel inventaire des deux côtés : il ne doit plus rester aucune différence.
  Titre 'Vérification'
  $VERIF_OK = $true; $TE = [Diagnostics.Stopwatch]::StartNew()
  # Avancement : fichiers lus sur le nombre attendu (les fichiers de chaque source, comptés deux fois : source et sauvegarde).
  $script:Unite = 'fichiers'; $script:TOTAL = [long]0; $script:FAIT = [long]0; $script:IC = 0; $script:NBC = 0; $script:DEJA = [long]0; $script:DEJA_N = 0
  for ($i = 0; $i -lt $NP; $i++) { if ($ACTIF[$i]) { $script:TOTAL += 2 * $INV_S[$i] } }
  $script:CHRONO.Restart(); $script:V_T = 0.0; $script:V_O = [long]0; $script:VITESSE = 0; $script:DERNIER = -1.0
  $LISTES_S = @($null) * $NP; $LISTES_D = @($null) * $NP
  for ($i = 0; $i -lt $NP; $i++) {
    if (-not $ACTIF[$i]) { continue }
    $LISTES_S[$i] = Inventaire $SOURCES[$i] $EXCLUSIONS[$i] "$($NOMS[$i]) : lecture de la source"; $script:FAIT += $LISTES_S[$i].F.Count
    $LISTES_D[$i] = Inventaire (Joindre $DISQUE $DESTINATIONS[$i]) $EXCLUSIONS[$i] "$($NOMS[$i]) : lecture de la sauvegarde"; $script:FAIT += $LISTES_D[$i].F.Count
  }
  $script:TOTAL = $script:FAIT; Barre 0 '' -force; $script:Unite = ''
  for ($i = 0; $i -lt $NP; $i++) {
    if (-not $ACTIF[$i]) { continue }
    $vs = $LISTES_S[$i]; $vd = $LISTES_D[$i]   # (PowerShell ne distingue pas $vs et $VS : noms distincts)
    $vr = Comparer $vs $vd
    $nf = @($vr.Plan | Where-Object { $_.T -in 'A', 'M', 'C', 'D' }).Count
    if ($nf -eq 0) { Ok "$($NOMS[$i]) : $(Nombre $vd.F.Count) fichier(s) sauvegardé(s), identique(s) à la source ($(Nombre $vs.F.Count))." }
    else { $VERIF_OK = $false; Alerte "$($NOMS[$i]) : $nf différence(s) entre la source ($(Nombre $vs.F.Count)) et la sauvegarde ($(Nombre $vd.F.Count)) – fichiers modifiés pendant la copie ? Relance le script." }
  }
  Temps 'Temps de vérification' $TE

  Titre 'Résultat'
  Ecrit "  Copiés : $(Nombre $NB_COP) · déplacés sans recopie : $(Nombre $NB_DEP) · mis à la corbeille : $(Nombre $script:NB_CORB)$(if ($NB_LIENS) { " · liens retirés : $(Nombre $NB_LIENS)" }) · durée totale : $(Chrono $T0.Elapsed.TotalSeconds)"
  Gris "  Corbeille : $CORBEILLE (vidée à la prochaine sauvegarde)"
  if ($ERREURS.Count) {
    Ecrit ''; Alerte "$($ERREURS.Count) erreur(s) :"
    foreach ($e in ($ERREURS | Select-Object -First 20)) { Ecrit "   • $e" }
    if ($ERREURS.Count -gt 20) { Ecrit "   … et $($ERREURS.Count - 20) autres" }
    if ($script:ERR_DETAIL.Count) { Gris "  Détail système : $($script:ERR_DETAIL[$script:ERR_DETAIL.Count - 1])" }
  }
  Ecrit ''
  if ($ERREURS.Count -eq 0 -and $VERIF_OK) { Ecrit '✅ Sauvegarde réussie.' Green; $CODE = 0 }
  else { Ecrit '⚠️  Sauvegarde terminée avec des avertissements : relis les lignes ci-dessus.' Yellow; $CODE = 2 }
  if ((EtapeIphone) -ne 0) { $CODE = 2 }
  $script:Etat = 'fini'
} finally {
  try { [Console]::CursorVisible = $true } catch {}   # curseur masqué pendant la copie
  # Fin normale, erreur ou Ctrl + C : on supprime le fichier à moitié copié et les fichiers temporaires. Ce qui a déjà été copié est conservé : la sauvegarde suivante reprendra là où elle s'est arrêtée.
  if ($script:FichierTmp) { SupprimerFichier $script:FichierTmp }
  if ($script:Etat -eq 'dossiers' -or $script:Etat -eq 'iphone') {
    Ecrit ''; Ecrit ''; if ($script:EnBarre) { Ecrit '' }   # sous les 3 lignes de la barre
    Alerte 'Sauvegarde interrompue. Ce qui a déjà été copié est conservé : relance le script pour terminer.'
  }
  if ($EstWindows) { try { [void][Sauvegarde.Veille]::SetThreadExecutionState([uint32]'0x80000000') } catch {} }
  if ($TMP -and [IO.Directory]::Exists($TMP)) { Remove-Item -LiteralPath $TMP -Recurse -Force -ErrorAction SilentlyContinue }
}
exit $CODE
