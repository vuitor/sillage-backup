#!/bin/zsh
#
# Sillage backup – copie-disque-a-disque-macOS.sh
# Copie d'un disque dur vers un autre (copie N-1), avec vérification du sens de la copie (macOS). Version 1.0.9 · Licence MIT
# Disk-to-disk copy (N-1 copy) with copy-direction checks (macOS). Documentation in French and English: README.md
#
# Lancement :  zsh copie-disque-a-disque-macOS.sh
#
# En bref : le script fait du disque de copie le reflet exact du disque d'origine. Il compare les deux disques, vérifie que la copie se fait dans le bon sens (l'origine doit être le disque le plus récent), affiche ce qui va changer (dans Terminal et dans un rapport HTML), puis, seulement après confirmation, copie les nouveautés, déplace ce qui a été déplacé et met de côté ce qui a été supprimé. Le disque d'origine n'est jamais modifié. Rien n'est modifié avant de taper « oui ».
#
# Vérification du sens de la copie, avant toute modification :
#   1. les deux disques sont reconnus par leur nom (et, si tu le souhaites, par leur identifiant de volume) ;
#   2. le disque d'origine ne doit pas porter la marque d'une copie faite par ce script (disques inversés) ;
#   3. la copie ne doit contenir aucun fichier plus récent que l'origine : sinon, la copie remplacerait des données récentes par des plus anciennes, et le script s'arrête.
#
# Après chaque copie, un fichier texte daté est écrit à la racine du disque de copie, par exemple « 2026-12-08 - Dernière sauvegarde.txt ». Il indique la date de la copie, son résultat et la liste des fichiers ajoutés, modifiés, déplacés et supprimés. Il remplace celui de la copie précédente.


# ═══════════════════════════════ CONFIGURATION ═══════════════════════════════
# À adapter avant le premier lancement : DISQUE_ORIGINE et DISQUE_COPIE (lignes marquées « À MODIFIER »). Le reste peut garder ses valeurs par défaut.

# Disque d'origine : le disque le plus à jour, qui est copié. Il n'est jamais modifié. Son point de montage, c'est-à-dire /Volumes/ suivi du nom du disque tel qu'il apparaît dans le Finder. À MODIFIER.
DISQUE_ORIGINE="/Volumes/NOM_DISQUE_ORIGINE"

# Disque de copie : le disque N-1, qui reçoit la copie. Son contenu devient identique à celui de l'origine. À MODIFIER.
DISQUE_COPIE="/Volumes/NOM_DISQUE_COPIE"

# Facultatif : identifiant de volume de chaque disque, pour ne jamais confondre deux disques qui porteraient le même nom. Il s'obtient avec la commande diskutil info "/Volumes/NOM" (ligne « Volume UUID »), et le script l'affiche à la confirmation 1. Vide = pas de vérification de l'identifiant.
UUID_ORIGINE=""
UUID_COPIE=""

# Dossiers du disque d'origine à ne pas copier, relatifs à la racine du disque, séparés par « ; » (ils ne sont ni copiés ni supprimés côté copie). Par défaut : la corbeille du script de sauvegarde, qui n'a pas besoin d'être recopiée.
EXCLUSIONS="_Corbeille de la derniere sauvegarde"

# Dossier, à la racine du disque de copie, qui reçoit les fichiers supprimés et les anciennes versions des fichiers modifiés. Il est vidé au début de la copie suivante.
CORBEILLE_NOM="_Corbeille de la derniere copie"

# Alerte si une copie retirerait plus de ce pourcentage de fichiers du disque de copie (par exemple si le disque d'origine n'est pas le bon).
SEUIL_ALERTE=30

# Fichiers ignorés partout, sur les deux disques (motifs du Finder : * = n'importe quoi). Ce sont des fichiers techniques de macOS ou d'applications, inutiles dans une copie.
FICHIERS_IGNORES=(
  .DS_Store         # réglages d'affichage des dossiers du Finder
  '._*'             # métadonnées macOS écrites sur certains disques
  .localized        # nom traduit des dossiers système
  $'Icon\r'         # icône personnalisée d'un dossier
  '~$*'             # fichiers de verrouillage de Microsoft Office
  '.~lock.*#'       # fichiers de verrouillage de LibreOffice
  '*.crdownload'    # téléchargements Chrome non terminés
  .apdisk           # fichier réseau de macOS
  .journal .journal_info_block   # fichiers internes des disques au format Mac OS étendu
)
# Dossiers système ignorés partout, avec tout leur contenu.
DOSSIERS_IGNORES=(
  .Spotlight-V100 .fseventsd .Trashes .TemporaryItems
  .DocumentRevisions-V100 .PKInstallSandboxManager .MobileBackups
  $'.HFS+ Private Directory Data\r' 'System Volume Information' '$RECYCLE.BIN'
)
# ══════════════════════════════════════════════════════════════════════════════

# À partir d'ici, rien n'a besoin d'être modifié pour un usage normal.

emulate -R zsh
# Les outils du système d'abord : des versions GNU installées avec Homebrew (coreutils) n'acceptent pas les mêmes options (stat -f, md5…) et fausseraient les résultats.
PATH="/usr/bin:/bin:/usr/sbin:/sbin${PATH:+:$PATH}"; export PATH
setopt NO_NOMATCH
zmodload zsh/datetime

SEP=$'\037'      # séparateur interne (caractère invisible, absent des noms de fichiers)
# Couleurs dans Terminal (désactivées si la sortie est redirigée vers un fichier).
if [[ -t 1 ]]; then R=$'\e[31m'; V=$'\e[32m'; J=$'\e[33m'; B=$'\e[1m'; G=$'\e[2m'; N=$'\e[0m'
else R= V= J= B= G= N=; fi

# Les caractères de contrôle (séquences d'échappement d'un nom de fichier piégé, par exemple) sont remplacés par « ? » avant affichage : un nom de fichier ne peut pas piloter le terminal.
propre() { print -r -- "${*//[[:cntrl:]]/?}"; }
erreur() { print -r -- "${R}⛔ $(propre "$*")${N}"; }
alerte() { print -r -- "${J}⚠️  $(propre "$*")${N}"; }
ok()     { print -r -- "${V}✓${N} $(propre "$*")"; }
titre()  { print -r -- ""; print -r -- "${B}$*${N}"; }

# Dossier temporaire privé pour les listes de fichiers et le rapport. Il est supprimé à la fin du script, quoi qu'il arrive (fin normale, erreur ou Ctrl + C).
TMP=$(mktemp -d "${TMPDIR:-/tmp}/copie-disque.XXXXXX") || { print "Impossible de créer un dossier temporaire."; exit 1; }
chmod 700 "$TMP"
CP_PID=""; FICHIER_TMP=""; CAF_PID=""
nettoyer() {
  [[ -t 1 ]] && printf '\033[?25h'   # curseur de nouveau visible (masqué pendant la copie)
  [[ -n $CAF_PID ]] && kill $CAF_PID 2>/dev/null
  [[ -n $TMP && -d $TMP ]] && rm -rf "$TMP"
}
# Ctrl + C : on arrête la copie en cours, on supprime le fichier à moitié copié, et on laisse le reste tel quel. La copie suivante reprendra là où elle s'est arrêtée.
interrompre() {
  [[ -n $CP_PID ]] && kill $CP_PID 2>/dev/null && wait $CP_PID 2>/dev/null
  local p; for p in $INV_PIDS; do tuer_arbre $p; done   # lectures en arrière-plan
  [[ -n $FICHIER_TMP && -f $FICHIER_TMP ]] && rm -f "$FICHIER_TMP"
  print ""; print ""; (( EN_BARRE )) && print ""   # sous les 3 lignes de la barre
  alerte "Copie interrompue. Ce qui a déjà été copié est conservé : relance le script pour terminer."
  nettoyer; exit 130
}
trap nettoyer EXIT
trap interrompre INT TERM

# ─────────────────────────────── Outils ───────────────────────────────
demander() {   # demander "question" → 0 si oui
  local rep
  while true; do
    print -rn -- "${B}$1${N} (o/n) : "
    read -r rep || exit 1
    case ${rep:l} in o|oui|y|yes) return 0;; n|non|no) return 1;; esac
    print "Réponds o ou n."
  done
}

lire_chemin() {   # lire_chemin VARIABLE "invite" : accepte un dossier glissé ; Entrée seule = inchangé (code 1)
  local rep
  print -rn -- "$2 "
  read -r rep || exit 1
  rep="${rep%"${rep##*[![:space:]]}"}"; rep="${rep#"${rep%%[![:space:]]*}"}"
  [[ -z $rep ]] && return 1
  rep="${rep//\\/}"; rep="${rep#\'}"; rep="${rep%\'}"; rep="${rep#\"}"; rep="${rep%\"}"
  [[ $rep != / ]] && rep="${rep%/}"
  typeset -g "$1=$rep"
}

taille() {  # octets → texte lisible (base 1000, comme le Finder)
  local -F o=${1:-0}; local -a u=(o ko Mo Go To); local -i i=1; local s
  while (( o >= 1000 && i < 5 )); do (( o /= 1000 )); (( ++i )); done
  if (( i == 1 )); then print -r -- "${o%.*} o"; else s=$(printf '%.1f' $o); print -r -- "${s/./,} ${u[i]}"; fi
}
# 12345 → « 12 345 »
nombre() { print -r -- "$1" | sed -e :a -e 's/\([0-9]\)\([0-9]\{3\}\)\($\| \)/\1 \2\3/;ta'; }
# secondes → « 3 min 20 s », « 1 h 45 » : temps restant estimé
duree()  { local s=${1%.*}; (( s < 60 )) && { print -r -- "${s} s"; return; }
           (( s < 3600 )) && { print -r -- "$((s/60)) min $((s%60)) s"; return; }; printf '%d h %02d\n' $((s/3600)) $((s%3600/60)); }   # 1 h 45
# secondes → « 42 s », « 3 min 05 s », « 1 h 02 min 05 s » : temps d'une étape
chrono() { local -i s=${1%.*}
           if (( s >= 3600 )); then printf '%d h %02d min %02d s\n' $(( s / 3600 )) $(( s % 3600 / 60 )) $(( s % 60 ))
           elif (( s >= 60 )); then printf '%d min %02d s\n' $(( s / 60 )) $(( s % 60 )); else printf '%d s\n' $s; fi; }
temps()  { print -r -- "  $1 : $(chrono $(( EPOCHREALTIME - $2 )))"; }   # temps "Temps de copie" DÉBUT
dans()   { [[ "$1/" == "$2/"* ]]; }                       # dans A B : A est B ou se trouve dans B
monte()  { mount | grep -qF " on $1 ("; }                 # un volume est monté sur ce chemin

# Rend un dossier supprimable : cp -p conserve les ACL (par exemple « interdire la suppression ») et le verrouillage (uchg, uappnd) des fichiers d'origine, comme ceux d'une sauvegarde iPhone, ce qui empêcherait rm de les effacer. On les retire, et on redonne le droit d'écriture. Les liens symboliques ne sont pas suivis.
deverrouiller() { chflags -R nouchg,nouappnd "$1" 2>/dev/null; chmod -R -N "$1" 2>/dev/null; chmod -R u+w "$1" 2>/dev/null; return 0; }   # le verrouillage d'abord : il bloque aussi chmod
# Déplace un élément sur le disque de sauvegarde. macOS refuse de déplacer un élément protégé : « Verrouillé » dans le Finder (uchg), ACL qui interdit la suppression, dossier sans droit d'écriture. Dans ce cas seulement, on retire la protection de l'élément, puis celle des dossiers de départ et d'arrivée, et on réessaie. En cas d'échec, l'erreur du système est ajoutée à $TMP/cp.err.
deplacer() {  # deplacer ANCIEN NOUVEAU
  mv "$1" "$2" 2>/dev/null && return 0
  [[ -e $1 ]] || return 1
  local d
  deverrouiller "$1"; mv "$1" "$2" 2>/dev/null && return 0
  for d in "${1:h}" "${2:h}"; do chflags nouchg,nouappnd "$d"; chmod -N "$d"; chmod u+w "$d"; done 2>/dev/null
  mv "$1" "$2" 2>>"$TMP/cp.err"
}

# Supprime un dossier (corbeille, ancienne sauvegarde iPhone), en 3 essais espacés de 2 secondes. Le Finder ou Spotlight peuvent recréer un fichier caché (.DS_Store, par exemple) dans un dossier ouvert pendant sa suppression : rm échoue alors avec « Directory not empty », et un nouvel essai suffit. En cas d'échec, la cause est dans $TMP/rm.err.
supprimer() {  # supprimer DOSSIER
  local n
  for n in 1 2 3; do
    deverrouiller "$1"
    rm -rf "$1" 2>"$TMP/rm.err" && return 0
    (( n < 3 )) && sleep 2
  done
  return 1
}
# Message d'échec : la 1re erreur de rm et ce qui reste dans le dossier (l'élément le plus profond d'abord, souvent le fichier en cause).
echec_suppression() {  # echec_suppression DOSSIER
  local reste=$(find "$1" -mindepth 1 -depth 2>/dev/null | head -1) nb=$(find "$1" -mindepth 1 2>/dev/null | wc -l | tr -d ' ')
  print -r -- "  Détail : $(propre "$(head -1 "$TMP/rm.err")")"
  [[ -n $reste ]] && print -r -- "  Reste : $(propre "${reste#$1/}")$( (( nb > 1 )) && print -r -- " et $(( nb - 1 )) autre(s) élément(s)")"
}

# Témoins d'opération en cours : un fichier caché dans la corbeille, posé au début d'une opération et retiré à la fin. S'il est encore là au lancement suivant, c'est que l'opération a été interrompue (Ctrl + C, disque débranché, coupure…) : la corbeille n'est alors PAS vidée, pour ne rien perdre de ce qui y avait déjà été mis.
marque_pose()   { mkdir -p "$CORBEILLE" && : > "$CORBEILLE/.en_cours_$1"; }   # dossiers | iphone
marque_retire() { rm -f "$CORBEILLE/.en_cours_$1"; }
interrompue()   { [[ -e "$CORBEILLE/.en_cours_dossiers" || -e "$CORBEILLE/.en_cours_iphone" ]]; }

# Empreinte d'un fichier, pour confirmer qu'un fichier déplacé est bien le même :
# tout le contenu s'il fait 2 Mo ou moins, sinon le premier et le dernier mégaoctet (assez fiable une fois la taille et la date identiques, et bien plus rapide).
empreinte() {  # empreinte FICHIER TAILLE
  if (( $2 <= 2097152 )); then md5 -q < "$1" 2>/dev/null
  else { head -c 1048576 < "$1"; tail -c 1048576 < "$1"; } 2>/dev/null | md5 -q; fi
}

# Clé de comparaison d'un chemin : sa forme Unicode composée (NFC). macOS considère « é » écrit en un caractère et « e » suivi d'un accent comme le même nom, mais leurs octets diffèrent : un disque HFS+ enregistre toujours la 2e forme, et un dossier cloud ou un autre outil peut fournir l'une ou l'autre. Sans cette clé, un dossier au nom accentué serait vu comme déplacé, puis recopié, à chaque sauvegarde.
# Chaque ligne reçoit en champ supplémentaire la clé de son dernier champ (le chemin). Sans perl (fourni avec macOS), la clé est le chemin tel quel.
if /usr/bin/perl -MUnicode::Normalize -MEncode -e 1 2>/dev/null; then
  cle() { /usr/bin/perl -MUnicode::Normalize -MEncode -ne 'chomp; my @c = split /\x1f/, $_, -1; my $p = $c[-1];
    my $k = eval { encode("UTF-8", NFC(decode("UTF-8", $p, Encode::FB_CROAK | Encode::LEAVE_SRC))) }; print join("\x1f", @c, defined $k ? $k : $p), "\n"'; }
else
  cle() { awk -F"$SEP" -v S="$SEP" '{ print $0 S $NF }'; }
fi

# ───────────────────────── Inventaire d'un dossier ─────────────────────────
# Liste tous les fichiers d'un dossier avec leur taille et leur date de modification, sans ouvrir leur contenu. Les noms ne sont jamais interprétés : espaces, accents, guillemets ou « & » ne posent pas de problème.
# Fichiers produits :
#   PREFIXE.f    une ligne par fichier : taille␟date␟chemin relatif␟clé de comparaison
#   PREFIXE.d    une ligne par sous-dossier : chemin relatif␟clé de comparaison
#   PREFIXE.l    les liens symboliques (ignorés, signalés)
#   PREFIXE.err  les éléments illisibles (autorisations)
#   PREFIXE.nl   le nombre de noms contenant un retour à la ligne (ignorés, signalés)
inventaire() {  # inventaire RACINE EXCLUSIONS PREFIXE
  local racine=$1 excl=$2 pre=$3 e
  # Dossiers à ne pas parcourir : dossiers système, fichiers temporaires du script, noms avec retour à la ligne, puis les exclusions propres à ce dossier.
  local -a prune=( -name '.~sauv-*' -o -name $'*\n*' )
  for e in "${DOSSIERS_IGNORES[@]}"; do prune+=( -o -name "$e" ); done
  for e in ${(s:;:)excl}; do e=${e%/}; e=${e#/}; [[ -n $e ]] && prune+=( -o -path "./$e" ); done
  # Fichiers à ignorer (liste FICHIERS_IGNORES de la configuration).
  local -a ignore=()
  for e in "${FICHIERS_IGNORES[@]}"; do ignore+=( ${ignore:+-o} -name "$e" ); done
  : > "$pre.err"
  ( cd "$racine" && find . \( "${prune[@]}" \) -prune -o -type f ! \( "${ignore[@]}" \) -print0 2>>"$pre.err" \
      | xargs -0 stat -f '%z%t%m%t%N' 2>>"$pre.err" ) \
    | awk -v S="$SEP" '{i=index($0,"\t");sz=substr($0,1,i-1);r=substr($0,i+1);j=index(r,"\t");
                       p=substr(r,j+1);sub(/^\.\//,"",p);print sz S substr(r,1,j-1) S p}' | cle > "$pre.f"
  ( cd "$racine" && find . \( "${prune[@]}" \) -prune -o -type d ! -name . -print 2>/dev/null ) | sed 's#^\./##' | cle > "$pre.d"
  ( cd "$racine" && find . \( "${prune[@]}" \) -prune -o -type l -print 2>/dev/null ) | sed 's#^\./##' > "$pre.l"
  ( cd "$racine" && find . -name $'*\n*' -print0 2>/dev/null | tr -cd '\0' | wc -c | tr -d ' ' ) > "$pre.nl"
}

# ─────────────────── Comparaison source / sauvegarde ───────────────────
# Compare les deux inventaires et écrit le « plan » : une ligne par action à faire.
#   Format : TYPE␟taille␟date␟ancienne taille␟ancienne date␟chemin␟ancien chemin
#   A  nouveau fichier, à copier
#   M  fichier modifié (taille ou date différente), à recopier ; l'ancienne version va à la corbeille
#   C  fichier déplacé ou renommé : on le déplace sur le disque, sans le recopier
#   D  fichier supprimé de la source : il va à la corbeille
#   R  dossier à créer · X dossier à retirer (dossiers vides compris)
#
# Comment un déplacement est reconnu : un fichier a disparu d'un endroit de la sauvegarde et un fichier de même taille et de même date est apparu ailleurs dans la source.
#   1. on associe d'abord ceux qui ont aussi le même nom (cas d'un dossier renommé ou déplacé) ;
#   2. puis ceux qui sont seuls dans leur cas (cas d'un fichier renommé) ;
#   3. s'il reste plusieurs candidats possibles, on ne devine pas : le fichier sera recopié.
# Ces déplacements présumés sont ensuite confirmés par leur contenu (verifier_deplacements).
# Les chemins sont comparés par leur clé (voir cle) ; le plan contient les vrais chemins.
comparer() {  # comparer PREFIXE_SOURCE PREFIXE_DEST PLAN
  awk -v S="$SEP" -v DF="$2.f" -v ST="$3.stats" '
    function base(p, n,a){ n=split(p,a,"/"); return a[n] }
    BEGIN { FS=S; OFS=S }
    # Lecture de la sauvegarde (fichier DF), puis de la source. c = clé du chemin, $3 = vrai chemin.
    FILENAME==DF { dsz[$4]=$1; dmt[$4]=$2; dp[$4]=$3; next }
    { c=$4; ns++
      if (c in dsz) { vu[c]=1; if (dsz[c]!=$1 || dmt[c]!=$2) print "M",$1,$2,dsz[c],dmt[c],$3,""; else id++ }
      else { na++; asz[na]=$1; amt[na]=$2; ap[na]=$3; ac[na]=c } }
    END {
      # Fichiers présents seulement dans la sauvegarde, indexés par taille + date
      for (c in dsz) { nd2++; if (!(c in vu)) { nd++; zs[nd]=dsz[c]; zm[nd]=dmt[c]; zp[nd]=dp[c]; zc[nd]=c
          if (dsz[c]>0) { k=dsz[c] SUBSEP dmt[c]; nk[k]++; lk[k,nk[k]]=nd } } }
      # Étape 1 : même taille, même date et même nom de fichier
      for (i=1;i<=na;i++) { if (asz[i]==0) continue; k=asz[i] SUBSEP amt[i]; if (!(k in nk)) continue; b=base(ac[i])
        for (j=1;j<=nk[k];j++) { d=lk[k,j]; if (pris[d]) continue; if (base(zc[d])==b) { pris[d]=1; dep[i]=d; break } } }
      # Étape 2 : même taille et même date, et un seul candidat de chaque côté
      for (i=1;i<=na;i++) { if ((i in dep) || asz[i]==0) continue; k=asz[i] SUBSEP amt[i]; if (k in nk) ra[k]++ }
      for (k in nk) for (j=1;j<=nk[k];j++) if (!pris[lk[k,j]]) { rd[k]++; dern[k]=lk[k,j] }
      for (i=1;i<=na;i++) { if ((i in dep) || asz[i]==0) continue; k=asz[i] SUBSEP amt[i]
        if (ra[k]==1 && rd[k]==1) { pris[dern[k]]=1; dep[i]=dern[k] } }
      # Écriture du plan, et des compteurs (inchangés, fichiers source, fichiers sauvegarde)
      for (i=1;i<=na;i++) if (i in dep) print "C",asz[i],amt[i],"","",ap[i],zp[dep[i]]; else print "A",asz[i],amt[i],"","",ap[i],""
      for (d=1;d<=nd;d++) if (!pris[d]) print "D",zs[d],zm[d],"","",zp[d],""
      print (id+0), (ns+0), (nd2+0) > ST
    }' "$2.f" "$1.f" > "$3"
  # Dossiers : à créer s'ils n'existent que dans la source, à retirer s'ils n'existent que sur le disque
  awk -v S="$SEP" -v DF="$2.d" 'BEGIN{FS=S;OFS=S} FILENAME==DF{dd[$2]=$1;next} {sd[$2]=1; if(!($2 in dd)) print "R","","","","",$1,""}
       END{for(x in dd) if(!(x in sd)) print "X","","","","",dd[x],""}' "$2.d" "$1.d" >> "$3"
}

# Confirme chaque déplacement présumé en comparant l'empreinte des deux fichiers.
# Si elles diffèrent, ce n'est pas le même fichier : il sera recopié, et l'ancien ira à la corbeille.
verifier_deplacements() {  # verifier_deplacements PLAN SOURCE DESTINATION
  local plan=$1 src=$2 dst=$3 t sz mt osz omt p p2 n=0 total h1 h2
  total=$(grep -c "^C$SEP" "$plan")
  (( total == 0 )) && return 0
  while IFS=$SEP read -r t sz mt osz omt p p2; do
    if [[ $t == C ]]; then
      (( ++n )); (( n % 20 == 0 || n == total )) && printf '\r\033[K    Vérification des déplacements : %d / %d' $n $total >&2
      h1=$(empreinte "$src/$p" $sz); h2=$(empreinte "$dst/$p2" $sz)
      if [[ -n $h1 && $h1 == $h2 ]]; then print -r -- "C$SEP$sz$SEP$mt$SEP$SEP$SEP$p$SEP$p2"
      else print -r -- "A$SEP$sz$SEP$mt$SEP$SEP$SEP$p$SEP"; print -r -- "D$SEP$sz$SEP$mt$SEP$SEP$SEP$p2$SEP"; fi
    else print -r -- "$t$SEP$sz$SEP$mt$SEP$osz$SEP$omt$SEP$p$SEP$p2"; fi
  done < "$plan" > "$plan.v"
  mv "$plan.v" "$plan"; print "" >&2
}

# ───────────────── Résumé (Terminal) et rapport (HTML) ─────────────────
# Ce programme awk lit le plan d'un dossier et produit soit un résumé texte pour Terminal (MODE=texte), soit une section du rapport HTML (MODE=html). Il écrit aussi les totaux dans le fichier STATS, utilisés ensuite pour le contrôle de l'espace disque.
# Dans le rapport : cartes de synthèse, barres de volume, dossiers les plus touchés, déplacements regroupés par dossier (avant → après), puis les listes détaillées (500 lignes au plus par catégorie, pour garder le rapport léger).
RESUME_AWK='
function cl(s){ gsub(/[\001-\037\177]/,"?",s); return s }   # caractères de contrôle neutralisés (affichage)
function to(o, i,s){ i=1; o+=0; while (o>=1000 && i<5){o/=1000;i++} s=(i==1)?sprintf("%d",o):sprintf("%.1f",o); sub(/\./,",",s); return s " " U[i] }
function esc(s){ gsub(/&/,"\\&amp;",s); gsub(/</,"\\&lt;",s); gsub(/>/,"\\&gt;",s); gsub(/"/,"\\&quot;",s); return s }
function grp(p, a,n){ n=split(p,a,"/"); if (n==1) return "(racine)"; if (n==2) return a[1]; return a[1] "/" a[2] }
function dn(p){ if (index(p,"/")==0) return "(racine)"; sub(/\/[^\/]*$/,"",p); return p }
function ladate(t, z,era,doe,yoe,y,doy,mp,d,m,s){ if (t=="") return ""; t=t+TZ; s=t%86400; z=(t-s)/86400; if (s<0){s+=86400;z--}
  z+=719468; era=int((z>=0?z:z-146096)/146097); doe=z-era*146097; yoe=int((doe-int(doe/1460)+int(doe/36524)-int(doe/146096))/365)
  y=yoe+era*400; doy=doe-(365*yoe+int(yoe/4)-int(yoe/100)); mp=int((5*doy+2)/153); d=doy-int((153*mp+2)/5)+1; m=mp+(mp<10?3:-9); if (m<=2) y++
  return sprintf("%04d-%02d-%02d %02d:%02d", y, m, d, int(s/3600), int((s%3600)/60)) }
function ligne(c1,c2,c3,c4){ return "<tr><td>" c1 "</td><td>" c2 "</td>" (c3==""?"":"<td class=\"n\">" c3 "</td>") (c4==""?"":"<td class=\"n\">" c4 "</td>") "</tr>" }
function barre(v,max, w){ w=(max>0)?int(v*100/max+0.5):0; if (v>0 && w<1) w=1; return w }
BEGIN { FS=S; split("o ko Mo Go To",U," ") }
{ t=$1; sz=$2+0; osz=$4+0; p=$6; p2=$7
  if (t=="A") { nA++; bA+=sz; g=grp(p); plus[g]+=sz; tg[g]=1
    if (nA<=MAX) rA=rA ligne(esc(p), ladate($3), to(sz), "") }
  else if (t=="M") { nM++; bM+=sz; bMo+=osz; g=grp(p); plus[g]+=sz; moins[g]+=osz; tg[g]=1
    if (nM<=MAX) rM=rM ligne(esc(p), ladate($5) " → " ladate($3), to(osz) " → " to(sz), "") }
  else if (t=="C") { nC++; bC+=sz; k=dn(p2) SUBSEP dn(p); if (!(k in mv)) { nk++; ok_[nk]=k; mvf[k]=dn(p2); mvt[k]=dn(p) } mv[k]++; mvb[k]+=sz
    if (nC<=MAX) rC=rC ligne(esc(p2), esc(p), to(sz), "") }
  else if (t=="D") { nD++; bD+=sz; g=grp(p); moins[g]+=sz; tg[g]=1
    if (nD<=MAX) rD=rD ligne(esc(p), ladate($3), to(sz), "") }
  else if (t=="R") { nR++; if (nR<=100) lR=lR "<li>" esc(p) "</li>" }
  else if (t=="X") { nX++; if (nX<=100) lX=lX "<li>" esc(p) "</li>" } }
END {
  for (g in tg) { ng++; gk[ng]=g; gv[ng]=plus[g]+moins[g] }
  for (i=1;i<=ng && i<=10;i++) { m=i; for (j=i+1;j<=ng;j++) if (gv[j]>gv[m]) m=j; x=gk[i]; gk[i]=gk[m]; gk[m]=x; x=gv[i]; gv[i]=gv[m]; gv[m]=x }
  for (i=1;i<=nk && i<=15;i++) { m=i; for (j=i+1;j<=nk;j++) if (mv[ok_[j]]>mv[ok_[m]]) m=j; x=ok_[i]; ok_[i]=ok_[m]; ok_[m]=x }
  print (nA+0), (bA+0), (nM+0), (bM+0), (bMo+0), (nC+0), (bC+0), (nD+0), (bD+0), (nR+0), (nX+0) > STATS
  if (MODE=="texte") {
    if (nA+nM+nC+nD+nR+nX==0) { printf "    Aucun changement : %d fichier(s) déjà à jour\n", ID; exit }
    printf "    + %-8s nouveaux     %10s\n", nA+0, to(bA)
    printf "    ~ %-8s modifiés     %10s  (ancienne version → corbeille)\n", nM+0, to(bM)
    printf "    → %-8s déplacés     %10s  (sans recopie)\n", nC+0, to(bC)
    printf "    − %-8s supprimés    %10s  (→ corbeille)\n", nD+0, to(bD)
    printf "    = %-8s inchangés\n", ID+0
    if (nR+nX>0) printf "    Dossiers : %d créé(s), %d retiré(s)\n", nR, nX
    if (ng>0) { printf "    Plus touchés :"; for (i=1;i<=ng && i<=3;i++) printf "%s %s (+%s / −%s)", (i>1?",":""), cl(gk[i]), to(plus[gk[i]]), to(moins[gk[i]]); printf "\n" }
    if (nk>0) { printf "    Déplacements :\n"; for (i=1;i<=nk && i<=5;i++) printf "      %s → %s (%d)\n", cl(mvf[ok_[i]]), cl(mvt[ok_[i]]), mv[ok_[i]]
                if (nk>5) printf "      … et %d autre(s) : voir le rapport détaillé\n", nk-5 }
    exit }
  print "<section><h2>" esc(NOM) "</h2><p class=\"chemin\">" esc(SRC) " → " esc(DST) (EXCL==""?"":" · exclus : " esc(EXCL)) "</p>"
  if (nA+nM+nC+nD+nR+nX==0) { print "<p class=\"rien\">Aucun changement : " ID " fichiers déjà à jour.</p></section>"; exit }
  print "<div class=\"cartes\">"
  print "<div class=\"carte a\"><b>" nA+0 "</b><span>Nouveaux</span><i>" to(bA) "</i></div>"
  print "<div class=\"carte m\"><b>" nM+0 "</b><span>Modifiés</span><i>" to(bM) "</i></div>"
  print "<div class=\"carte c\"><b>" nC+0 "</b><span>Déplacés / renommés</span><i>" to(bC) " sans recopie</i></div>"
  print "<div class=\"carte d\"><b>" nD+0 "</b><span>Supprimés</span><i>" to(bD) " → corbeille</i></div>"
  print "<div class=\"carte i\"><b>" ID+0 "</b><span>Inchangés</span><i>&nbsp;</i></div></div>"
  mx=bA+bM; if (bC>mx) mx=bC; if (bD+bMo>mx) mx=bD+bMo
  print "<h3>Volume</h3><div class=\"vol\">"
  print "<div><span>Copié sur le disque</span><em class=\"a\" style=\"width:" barre(bA+bM,mx) "%\"></em><i>" to(bA+bM) "</i></div>"
  print "<div><span>Déplacé sur le disque</span><em class=\"c\" style=\"width:" barre(bC,mx) "%\"></em><i>" to(bC) "</i></div>"
  print "<div><span>Mis à la corbeille</span><em class=\"d\" style=\"width:" barre(bD+bMo,mx) "%\"></em><i>" to(bD+bMo) "</i></div></div>"
  if (ng>0) { gm=0; for (i=1;i<=ng && i<=10;i++) { v=plus[gk[i]]; if (moins[gk[i]]>v) v=moins[gk[i]]; if (v>gm) gm=v }
    print "<h3>Dossiers les plus touchés</h3><table class=\"grp\"><tr><th>Dossier</th><th>Ajouté</th><th>Retiré</th></tr>"
    for (i=1;i<=ng && i<=10;i++) { g=gk[i]
      print "<tr><td>" esc(g) "</td><td><em class=\"a\" style=\"width:" barre(plus[g],gm) "%\"></em> " to(plus[g]) "</td><td><em class=\"d\" style=\"width:" barre(moins[g],gm) "%\"></em> " to(moins[g]) "</td></tr>" }
    print "</table>" }
  if (nk>0) { print "<h3>Déplacements et renommages</h3><table><tr><th>Avant</th><th>Après</th><th class=\"n\">Fichiers</th><th class=\"n\">Taille</th></tr>"
    for (i=1;i<=nk && i<=15;i++) { k=ok_[i]; print ligne(esc(mvf[k]), esc(mvt[k]), mv[k], to(mvb[k])) }
    if (nk>15) print "<tr><td colspan=\"4\" class=\"plus\">… et " nk-15 " autres groupes (liste complète ci-dessous)</td></tr>"
    print "</table>" }
  if (nA) print "<details><summary>Nouveaux (" nA ")</summary><table><tr><th>Fichier</th><th>Date</th><th class=\"n\">Taille</th></tr>" rA (nA>MAX?"<tr><td colspan=\"3\" class=\"plus\">… et " nA-MAX " autres</td></tr>":"") "</table></details>"
  if (nM) print "<details><summary>Modifiés (" nM ")</summary><table><tr><th>Fichier</th><th>Date avant → après</th><th class=\"n\">Taille avant → après</th></tr>" rM (nM>MAX?"<tr><td colspan=\"3\" class=\"plus\">… et " nM-MAX " autres</td></tr>":"") "</table></details>"
  if (nC) print "<details><summary>Déplacés ou renommés (" nC ")</summary><table><tr><th>Avant</th><th>Après</th><th class=\"n\">Taille</th></tr>" rC (nC>MAX?"<tr><td colspan=\"3\" class=\"plus\">… et " nC-MAX " autres</td></tr>":"") "</table></details>"
  if (nD) print "<details><summary>Supprimés (" nD ")</summary><table><tr><th>Fichier</th><th>Date</th><th class=\"n\">Taille</th></tr>" rD (nD>MAX?"<tr><td colspan=\"3\" class=\"plus\">… et " nD-MAX " autres</td></tr>":"") "</table></details>"
  if (nR) print "<details><summary>Dossiers créés (" nR ")</summary><ul>" lR (nR>100?"<li>…</li>":"") "</ul></details>"
  if (nX) print "<details><summary>Dossiers retirés (" nX ")</summary><ul>" lX (nX>100?"<li>…</li>":"") "</ul></details>"
  print "</section>" }'

resumer() {  # resumer MODE i   (plan trié par type, puis du plus gros au plus petit fichier)
  local i=$2
  sort -t "$SEP" -k1,1 -k2,2nr "$TMP/p$i" | awk -v S="$SEP" -v MODE=$1 -v MAX=500 -v TZ=$TZ_SEC -v STATS="$TMP/r$i" \
    -v ID="${IDENT[i]}" -v NOM="${NOMS[i]}" -v SRC="${SOURCES[i]}" -v DST="$DISQUE_COPIE" -v EXCL="$EXCLUSIONS" "$RESUME_AWK"
}

# Début du rapport HTML : styles (clair et sombre automatiques), sans aucune ressource externe.
entete_html() {
  cat << HTML
<!doctype html><html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Analyse de sauvegarde</title><style>
:root{--fond:#fafaf8;--carte:#fff;--texte:#1d1d1b;--doux:#6b6b66;--bord:#e4e3de;--a:#1d9e75;--m:#ba7517;--c:#534ab7;--d:#d85a30;--i:#888780}
@media (prefers-color-scheme:dark){:root{--fond:#1a1a19;--carte:#242423;--texte:#ecebe6;--doux:#a3a29c;--bord:#3a3a37;--a:#5dcaa5;--m:#ef9f27;--c:#afa9ec;--d:#f0997b;--i:#b4b2a9}}
body{margin:0;padding:24px 16px 48px;background:var(--fond);color:var(--texte);font:15px/1.5 -apple-system,BlinkMacSystemFont,"Helvetica Neue",sans-serif}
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
HTML
}

# ───────────────────── Copie avec barre de progression ─────────────────────
# Variables partagées par la barre : TOTAL (octets à copier), FAIT (octets déjà copiés), IC / NBC (numéro du fichier / nombre de fichiers), T1 (heure de début).
typeset -i VITESSE=0 V_O=0; typeset -F V_T=0 T1=0
LARGEUR=$(tput cols 2>/dev/null); [[ $LARGEUR == <-> ]] || LARGEUR=80
trap 'LARGEUR=$(tput cols 2>/dev/null); [[ $LARGEUR == <-> ]] || LARGEUR=80' WINCH   # fenêtre redimensionnée pendant la copie

# Barre sur trois lignes, raccourcies à la largeur de la fenêtre :
#   1. barre, pourcentage, volume copié / total, vitesse actuelle ;
#   2. volume et nombre de fichiers restants, temps restant estimé (d'après la vitesse moyenne) ;
#   3. le chemin du fichier en cours, sur toute la largeur (raccourci par le début s'il est trop long, pour garder le nom du fichier).
# Le curseur est masqué pendant la copie. Sans NOM, la barre est terminée : les lignes 2 et 3 sont effacées et le curseur, de nouveau visible, reste au début de la 2e.
EN_BARRE=0
barre() {  # barre OCTETS_DU_FICHIER_EN_COURS NOM
  local -i cur=$(( FAIT + $1 )) pct=0 w=20 n
  (( TOTAL > 0 )) && pct=$(( cur * 100 / TOTAL )); (( pct > 100 )) && pct=100
  n=$(( pct * w / 100 ))
  local -F now=$EPOCHREALTIME el
  el=$(( now - T1 ))
  if (( now - V_T >= 2 )); then VITESSE=$(( (cur - V_O) / (now - V_T) )); V_T=$now; V_O=$cur; fi
  local plein="" vide="" ligne reste
  repeat $n plein+="█"; repeat $(( w - n )) vide+="░"
  local -i copie=$(( cur - ${DEJA:-0} )) faits=$(( IC - 1 - ${DEJA_N:-0} )) restants=$(( NBC - IC + 1 )) rest=$(( TOTAL > cur ? TOTAL - cur : 0 ))
  if [[ $UNITE == fichiers ]]; then   # vérification : avancement en nombre de fichiers lus
    ligne="[$plein$vide] $pct % • $cur / $TOTAL fichiers"; (( VITESSE > 0 )) && ligne+=" • $VITESSE fichiers/s"
    reste="Reste $rest fichiers • Temps restant : "
  else
    ligne="[$plein$vide] $pct % • $(taille $cur) / $(taille $TOTAL)"; (( VITESSE > 0 )) && ligne+=" • $(taille $VITESSE)/s"
    reste="Reste $(taille $rest) • $restants fichier(s) • Temps restant : "
  fi
  if (( copie > 0 && el > 3 )); then
    local -F eta=$(( rest * el / copie ))
    # Beaucoup de petits fichiers : chaque fichier a un coût fixe, et l'estimation d'après le nombre de fichiers restants est alors la plus juste. On garde la plus longue des deux.
    (( faits > 0 && restants * el / faits > eta )) && eta=$(( restants * el / faits ))
    reste+="~$(duree $eta)"
  else reste+="calcul…"; fi
  (( ${#ligne} >= LARGEUR )) && ligne=${ligne[1,$(( LARGEUR - 1 ))]}
  (( ${#reste} >= LARGEUR )) && reste=${reste[1,$(( LARGEUR - 1 ))]}
  local nom=${2//[[:cntrl:]]/?}; local -i place=$(( LARGEUR - 1 ))
  (( place > 1 && ${#nom} > place )) && nom="…${nom[-$(( place - 1 )),-1]}"
  # Un seul affichage par mise à jour, pour éviter tout scintillement.
  if [[ -n $2 ]]; then printf '\033[?25l\r\033[K%s\n\033[K%s\n\033[K%s\033[2A\r' "$ligne" "$reste" "$nom"; EN_BARRE=1   # retour au début de la 1re ligne
  else printf '\033[?25l\r\033[K%s\n\033[K\n\033[K\033[1A\033[?25h' "$ligne"; EN_BARRE=0; fi
}

# Tâches en arrière-plan (lectures, comparaison) : une ligne d'avancement est mise à jour pendant qu'elles tournent. Un Ctrl + C les arrête toutes (voir interrompre).
INV_PIDS=(); LIB=""; PREFS=()
en_fond() {  # en_fond AFFICHAGE COMMANDE… : lance COMMANDE en arrière-plan et appelle AFFICHAGE toutes les 0,3 s jusqu'à la fin
  local aff=$1; shift
  "$@" & INV_PIDS+=($!)
  while kill -0 ${INV_PIDS[-1]} 2>/dev/null; do $aff; sleep 0.3; done
  wait ${INV_PIDS[-1]} 2>/dev/null; INV_PIDS[-1]=()
}
# Deux lectures en même temps : les deux dossiers sont en général sur deux disques différents, la lecture prend alors le temps du plus lent au lieu de la somme des deux.
lire_deux() { inventaire "$1" "$2" "$3" & inventaire "$4" "$5" "$6" & wait; }   # lire_deux RACINE1 EXCL1 PREFIXE1 RACINE2 EXCL2 PREFIXE2
compte() { local -i n=0; local p; for p in $PREFS; do (( n += $(wc -l < "$p.f" 2>/dev/null || print 0) )); done; print $n; }   # fichiers déjà lus dans les listes PREFS
# Affichages : pendant l'analyse, une ligne qui tourne (fichiers lus et temps écoulé depuis le début de l'analyse) ; pendant la vérification, la barre de progression.
aff_lecture()     { printf '\r\033[K%s' "  $LIB : $(nombre $(compte)) fichiers lus · $(chrono $(( EPOCHREALTIME - TE )))"; }
aff_comparaison() { printf '\r\033[K%s' "  $LIB : comparaison des listes · $(chrono $(( EPOCHREALTIME - TE )))"; }
aff_verif()       { barre $(compte) "$LIB"; }
# Arrête un processus et tous ceux qu'il a lancés (lecture ou comparaison en arrière-plan, en cas de Ctrl + C). Il est d'abord suspendu, pour ne plus rien lancer.
tuer_arbre() { local p; kill -STOP $1 2>/dev/null; for p in $(pgrep -P $1 2>/dev/null); do tuer_arbre $p; done; kill -TERM $1 2>/dev/null; kill -CONT $1 2>/dev/null; }

# Copie un fichier en conservant sa date (indispensable pour la comparaison suivante).
# Les gros fichiers (plus de 50 Mo) sont copiés en arrière-plan pour faire avancer la barre pendant la copie. En cas d'échec, nouvel essai sans les attributs étendus (utile pour certains volumes, comme un coffre Cryptomator).
copier_un() {  # copier_un SOURCE CIBLE TAILLE [NOM AFFICHÉ]
  local rc
  [[ -e $2 ]] && deverrouiller "$2"   # reste verrouillé d'une copie interrompue
  rm -f "$2"; FICHIER_TMP=$2
  if (( $3 > 50000000 )); then
    cp -p "$1" "$2" 2>>"$TMP/cp.err" & CP_PID=$!
    while kill -0 $CP_PID 2>/dev/null; do barre $(stat -f %z "$2" 2>/dev/null || print 0) "${4:-${1:t}}"; sleep 0.4; done
    wait $CP_PID; rc=$?; CP_PID=""
  else cp -p "$1" "$2" 2>>"$TMP/cp.err"; rc=$?; fi
  if (( rc != 0 )); then rm -f "$2"; cp -pX "$1" "$2" 2>>"$TMP/cp.err"; rc=$?; fi   # sans attributs étendus
  if (( rc != 0 )) || [[ $(stat -f %z "$2" 2>/dev/null) != $(stat -f %z "$1" 2>/dev/null) ]]; then rm -f "$2"; FICHIER_TMP=""; return 1; fi
  [[ $(stat -f %m "$2") == $(stat -f %m "$1") ]] || touch -r "$1" "$2"
  FICHIER_TMP=""
}


# ═══════════════════════════════ DÉBUT ═══════════════════════════════
# Le script tient en un seul « dossier » : la racine du disque d'origine copiée vers la racine du disque de copie. Les fonctions communes (inventaire, comparaison, rapport) l'utilisent sous la forme de listes à un élément.
MARQUE=".sillage-copie"          # carte d'identité de la copie, écrite à la racine du disque de copie
FICHIERS_IGNORES+=("$MARQUE" '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9] - Derni*re sauvegarde.txt')   # fichiers propres à la copie, jamais comparés
DISQUE_ORIGINE=${DISQUE_ORIGINE%/}; DISQUE_COPIE=${DISQUE_COPIE%/}
NP=1
EXCL_TOUT="$EXCLUSIONS;$CORBEILLE_NOM"    # la corbeille de la copie n'est jamais comparée
NOMS=("${DISQUE_ORIGINE:t} → ${DISQUE_COPIE:t}"); SOURCES=("$DISQUE_ORIGINE"); EXCLUSIONS_L=("$EXCLUSIONS")
CORBEILLE="$DISQUE_COPIE/$CORBEILLE_NOM"

# Vérifications préalables : macOS, outils système, cohérence de la configuration.
[[ $(uname -s) == Darwin ]] || { erreur "Ce script est prévu pour macOS."; exit 1; }
for outil in find stat xargs awk sort cp mv md5 head tail df du diskutil mount touch; do
  command -v $outil > /dev/null || { erreur "Outil système introuvable : $outil"; exit 1; }
done
z=$(date +%z); TZ_SEC=$(( 10#${z:1:2} * 3600 + 10#${z:3:2} * 60 )); [[ ${z:0:1} == - ]] && TZ_SEC=$(( -TZ_SEC ))
IDENT=(0)

print -r -- "${B}Copie de disque à disque${N}  ${G}$(date '+%Y-%m-%d %H:%M')${N}"

# Contrôle des chemins : deux disques différents, montés dans /Volumes, et des noms simples.
valider() {
  local bon=1 e
  for d in "$DISQUE_ORIGINE" "$DISQUE_COPIE"; do
    [[ $d == /Volumes/?* && $d != /Volumes/*/* ]] || { erreur "Un disque doit être indiqué par /Volumes/ suivi de son nom (actuel : $d)."; bon=0; }
    [[ "/$d/" != */../* && "/$d/" != */./* ]] || { erreur "Le chemin d'un disque ne doit contenir ni « . » ni « .. » (actuel : $d)."; bon=0; }
  done
  [[ $DISQUE_ORIGINE != "$DISQUE_COPIE" ]] || { erreur "DISQUE_ORIGINE et DISQUE_COPIE désignent le même disque."; bon=0; }
  [[ -n $CORBEILLE_NOM && $CORBEILLE_NOM != */* && $CORBEILLE_NOM != . && $CORBEILLE_NOM != .. ]] || { erreur "CORBEILLE_NOM doit être un simple nom de dossier."; bon=0; }
  for e in ${(s:;:)EXCLUSIONS}; do
    [[ "/$e/" != */../* ]] || { erreur "EXCLUSIONS : « $e » ne doit pas contenir « .. »."; bon=0; }
  done
  (( bon ))
}

# Informations sur un disque monté : chiffrement (FileVault ou APFS chiffré) et identifiant de volume.
info_disque() {  # info_disque CHEMIN → « oui|non␟UUID »
  diskutil info "$1" 2>/dev/null | awk -F: -v S="$SEP" '
    /FileVault:/   { v=$2; sub(/^[ \t]+/,"",v); fv=(v ~ /^Yes/) ? "oui" : "non" }
    /Volume UUID:/ { u=$2; sub(/^[ \t]+/,"",u); uuid=u }
    END { print (fv=="" ? "non" : fv) S uuid }'
}

# Les deux disques doivent être branchés ; la copie doit être accessible en écriture. On vérifie aussi que ce sont bien deux disques différents (numéro de périphérique et identifiant de volume).
etat_disques() {
  local rep d
  while true; do
    local manque=()
    for d in "$DISQUE_ORIGINE" "$DISQUE_COPIE"; do monte "$d" || manque+=("$d"); done
    (( ${#manque} )) || break
    for d in "${manque[@]}"; do erreur "Disque non branché ou verrouillé : $d"; done
    print -rn -- "Branche-le et déverrouille-le, puis Entrée (q = quitter) : "; read -r rep || exit 1
    [[ ${rep:l} == q ]] && exit 0
  done
  [[ -w $DISQUE_COPIE ]] || { erreur "Le disque de copie est en lecture seule : $DISQUE_COPIE"; exit 1; }
  [[ $(stat -f %d "$DISQUE_ORIGINE") != $(stat -f %d "$DISQUE_COPIE") ]] || { erreur "DISQUE_ORIGINE et DISQUE_COPIE sont le même disque."; exit 1; }
  IFS=$SEP read -r CHIF_O UUID_O < <(info_disque "$DISQUE_ORIGINE")
  IFS=$SEP read -r CHIF_C UUID_C < <(info_disque "$DISQUE_COPIE")
  if [[ -n $UUID_O && $UUID_O == $UUID_C ]]; then erreur "Les deux disques ont le même identifiant de volume : c'est le même disque."; exit 1; fi
  if [[ -n $UUID_ORIGINE && ${UUID_O:u} != ${UUID_ORIGINE:u} ]]; then
    erreur "Le disque monté sur $DISQUE_ORIGINE n'est pas le disque d'origine attendu (identifiant ${UUID_O:-inconnu} au lieu de $UUID_ORIGINE). Rien n'a été fait."; exit 1
  fi
  if [[ -n $UUID_COPIE && ${UUID_C:u} != ${UUID_COPIE:u} ]]; then
    erreur "Le disque monté sur $DISQUE_COPIE n'est pas le disque de copie attendu (identifiant ${UUID_C:-inconnu} au lieu de $UUID_COPIE). Rien n'a été fait."; exit 1
  fi
}

# Lit une valeur de la carte d'identité d'un disque (fichier MARQUE) : origine, uuid_origine, date, statut.
lire_marque() { [[ -f "$1/$MARQUE" ]] && awk -F= -v K="$2" '$1==K { sub(/^[^=]*=/,""); print; exit }' "$1/$MARQUE"; }
ecrire_marque() {  # ecrire_marque STATUT
  { print -r -- "# Carte d'identité de la copie, écrite par copie-disque-a-disque-macOS.sh. Ne pas supprimer : elle sert à vérifier le sens de la copie."
    print -r -- "origine=${DISQUE_ORIGINE:t}"; print -r -- "uuid_origine=$UUID_O"
    print -r -- "date=$(date +%s)"; print -r -- "statut=$1"; } > "$DISQUE_COPIE/$MARQUE.tmp" && mv "$DISQUE_COPIE/$MARQUE.tmp" "$DISQUE_COPIE/$MARQUE"
}

# ─────────────── Confirmation 1 : les disques et le sens de la copie ───────────────
valider || exit 1
etat_disques
# La corbeille ne doit pas être un lien symbolique (voir aussi l'analyse, qui refuse tout lien sur la copie).
[[ -L $CORBEILLE ]] && { erreur "La corbeille du disque de copie est un lien symbolique : $CORBEILLE. Par sécurité, rien n'a été fait."; exit 1; }
titre "Confirmation 1/3 – Disques"
print -r -- "  ${B}Origine${N} (le plus à jour, jamais modifié) : $DISQUE_ORIGINE"
print -r -- "      identifiant : ${UUID_O:-inconnu}${UUID_ORIGINE:+  ${V}(vérifié)${N}} · $( [[ $CHIF_O == oui ]] && print chiffré || print 'non chiffré')"
print -r -- "  ${B}Copie${N} (N-1, reçoit la copie)              : $DISQUE_COPIE"
print -r -- "      identifiant : ${UUID_C:-inconnu}${UUID_COPIE:+  ${V}(vérifié)${N}} · $( [[ $CHIF_C == oui ]] && print chiffré || print 'non chiffré')"
print -r -- "  Sens : ${B}${DISQUE_ORIGINE:t}  →  ${DISQUE_COPIE:t}${N}"
[[ -n $EXCLUSIONS ]] && print -r -- "  ${G}Non copiés : $EXCLUSIONS${N}"
print -r -- "  ${G}Corbeille : $CORBEILLE${N}"
if ! demander "Copier « ${DISQUE_ORIGINE:t} » vers « ${DISQUE_COPIE:t} » ?"; then
  print -r -- "Rien n'a été fait. Pour changer de disques ou de sens, modifie DISQUE_ORIGINE et DISQUE_COPIE en haut du script."; exit 0
fi
if [[ $CHIF_C != oui ]]; then
  alerte "macOS n'indique pas que le disque de copie est chiffré : son contenu y sera lisible par quiconque le branche."
  demander "Continuer quand même ?" || exit 0
fi

# Carte d'identité : l'origine ne doit pas être une copie faite par ce script (disques inversés).
if [[ -f "$DISQUE_ORIGINE/$MARQUE" ]]; then
  d=$(lire_marque "$DISQUE_ORIGINE" date)
  erreur "Le disque d'origine « ${DISQUE_ORIGINE:t} » est lui-même une copie (de « $(lire_marque "$DISQUE_ORIGINE" origine) »${d:+, faite le $(date -r $d '+%Y-%m-%d %H:%M')})."
  print -r -- "  Les disques semblent inversés : le plus ancien ne doit pas écraser le plus récent. Rien n'a été fait."
  print -r -- "  Vérifie DISQUE_ORIGINE et DISQUE_COPIE en haut du script."
  exit 1
fi
MARQUE_ORIG=$(lire_marque "$DISQUE_COPIE" origine); MARQUE_UUID=$(lire_marque "$DISQUE_COPIE" uuid_origine)
MARQUE_DATE=$(lire_marque "$DISQUE_COPIE" date); MARQUE_STATUT=$(lire_marque "$DISQUE_COPIE" statut)
if [[ -f "$DISQUE_COPIE/$MARQUE" ]]; then
  if [[ -n $MARQUE_UUID && -n $UUID_O && $MARQUE_UUID != $UUID_O ]]; then
    alerte "Le disque de copie a été rempli à partir d'un autre disque (« $MARQUE_ORIG »). Son contenu sera remplacé par celui de « ${DISQUE_ORIGINE:t} »."
    demander "Continuer quand même ?" || exit 0
  fi
elif [[ -n $(ls -A "$DISQUE_COPIE" 2>/dev/null | grep -v -x -e '.Spotlight-V100' -e '.fseventsd' -e '.Trashes' -e '.TemporaryItems' -e '.DS_Store' -e "$CORBEILLE_NOM") ]]; then
  alerte "Le disque de copie n'est pas vide et n'a jamais reçu de copie de ce script. Ce qui n'existe pas sur l'origine ira dans la corbeille (vidée à la copie suivante)."
  demander "Continuer ?" || exit 0
fi

# ─────────────── Analyse ───────────────
# Inventaire des deux disques, comparaison, confirmation des déplacements. caffeinate empêche le Mac de se mettre en veille tant que le script tourne.
titre "Analyse des changements"
TE=$EPOCHREALTIME
command -v caffeinate > /dev/null && { caffeinate -i -w $$ & CAF_PID=$!; }
AVERT=()
# Les deux disques sont lus en même temps.
LIB="Origine et copie"; PREFS=("$TMP/s1" "$TMP/d1"); : > "$TMP/s1.f"; : > "$TMP/d1.f"
en_fond aff_lecture lire_deux "$DISQUE_ORIGINE" "$EXCL_TOUT" "$TMP/s1" "$DISQUE_COPIE" "$EXCL_TOUT" "$TMP/d1"
# Liens symboliques présents sur la copie (copiés autrefois par un autre outil, par exemple ceux d'un dossier node_modules) : le script ne copie jamais les liens, ils n'ont donc rien à faire là. Ils sont retirés au lancement, avant toute autre opération, pour qu'aucune écriture ne puisse passer par eux. Un lien ne contient aucune donnée : sa cible est notée dans le journal de la corbeille et dans le fichier « Dernière sauvegarde ».
NL=$(grep -c . "$TMP/d1.l")
en_fond aff_comparaison comparer "$TMP/s1" "$TMP/d1" "$TMP/p1"
read -r IDENT[1] ns nd < <(tr "$SEP" ' ' < "$TMP/p1.stats")
printf '\r\033[K%s\n' "  Origine : $(nombre $ns) fichier(s) · copie : $(nombre $nd) fichier(s)"
verifier_deplacements "$TMP/p1" "$DISQUE_ORIGINE" "$DISQUE_COPIE"
temps "Temps d'analyse" $TE
if (( ns == 0 && nd > 0 )); then
  erreur "Le disque d'origine est vide alors que la copie contient $nd fichiers. Par sécurité, rien n'a été fait."; exit 1
fi
(( NL )) && AVERT+=("$(nombre $NL) lien(s) symbolique(s) sur la copie, retiré(s) au lancement (par ex. $(head -1 "$TMP/d1.l")). Leur cible est notée dans le journal de la corbeille.")
e=$(grep -c . "$TMP/s1.err"); (( e )) && AVERT+=("Origine : $e élément(s) illisible(s) ignoré(s), par ex. $(head -1 "$TMP/s1.err")")
e=$(grep -c . "$TMP/s1.l"); (( e )) && AVERT+=("Origine : $e lien(s) symbolique(s) ignoré(s), par ex. $(head -1 "$TMP/s1.l")")
e=$(<"$TMP/s1.nl"); (( e )) && AVERT+=("Origine : $e élément(s) dont le nom contient un retour à la ligne, ignoré(s)")

# ─────────────── Vérification 2 : le sens de la copie ───────────────
# La copie ne doit contenir aucun fichier plus récent que l'origine. Sont comptés : les fichiers modifiés dont la version de la copie est plus récente que celle de l'origine, et les fichiers qui n'existent que sur la copie et sont plus récents que le fichier le plus récent de l'origine. Les dates sont comparées à 2 secondes près.
titre "Vérification 2/3 – Sens de la copie"
RECENT_O=$(awk -F"$SEP" 'BEGIN{m=0} $2>m{m=$2} END{print m+0}' "$TMP/s1.f")
RECENT_C=$(awk -F"$SEP" 'BEGIN{m=0} $2>m{m=$2} END{print m+0}' "$TMP/d1.f")
awk -F"$SEP" -v RO=$RECENT_O '($1=="M" && $5>$3+2) || ($1=="D" && $3>RO+2) { print $1 "\t" $6 }' "$TMP/p1" > "$TMP/recents"
NB_RECENTS=$(grep -c . "$TMP/recents")
(( RECENT_O )) && print -r -- "  Origine : dernière modification le $(date -r $RECENT_O '+%Y-%m-%d %H:%M')"
(( RECENT_C )) && print -r -- "  Copie   : dernière modification le $(date -r $RECENT_C '+%Y-%m-%d %H:%M')"
if [[ -n $MARQUE_DATE ]]; then
  print -r -- "  Dernière copie : $(date -r $MARQUE_DATE '+%Y-%m-%d %H:%M') depuis « $MARQUE_ORIG »$( [[ $MARQUE_STATUT == "en cours" ]] && print ' (interrompue)')"
else
  print -r -- "  Dernière copie : aucune (première copie vers ce disque)"
fi
if (( NB_RECENTS > 0 )); then
  print ""
  erreur "La copie contient $(nombre $NB_RECENTS) fichier(s) plus récent(s) que l'origine : copier remplacerait des données récentes par des plus anciennes."
  awk -F'\t' '{ print "     " ($1=="M" ? "modifié sur la copie : " : "seulement sur la copie : ") $2 }' "$TMP/recents" | head -10 | while IFS= read -r l; do print -r -- "$(propre "$l")"; done
  (( NB_RECENTS > 10 )) && print -r -- "     … et $(( NB_RECENTS - 10 )) autre(s)"
  print -r -- "  Les disques sont peut-être inversés : vérifie DISQUE_ORIGINE et DISQUE_COPIE."
  print -r -- "  Si ces fichiers ont été modifiés sur la copie par erreur, récupère-les ou supprime-les toi-même, puis relance. Par sécurité, rien n'a été fait."
  exit 1
fi
ok "Sens vérifié : la copie ne contient rien de plus récent que l'origine."

# ─────────────── Résumé, rapport et contrôles ───────────────
titre "${NOMS[1]}  ${G}$DISQUE_ORIGINE → $DISQUE_COPIE${N}"
resumer texte 1
RAPPORT="$TMP/rapport.html"
entete_html > "$RAPPORT"
resumer html 1 > "$TMP/sections.html"
read -r nA bA nM bM bMo nC bC nD bD nR nX < <(tr "$SEP" ' ' < "$TMP/r1")
TOTAL_COPIE=$(( bA + bM )); TOTAL_FICHIERS=$(( nA + nM )); TOTAL_CORB=$(( bD + bMo )); TOTAL_CHANG=$(( nA + nM + nC + nD + nR + nX + NL ))
if (( nd >= 50 && nD * 100 / nd >= SEUIL_ALERTE )); then
  AVERT+=("$(( nD * 100 / nd )) % des fichiers de la copie seraient retirés ($nD sur $nd). Vérifie que le disque d'origine est le bon.")
fi
LIBRE=$(df -k "$DISQUE_COPIE" | awk 'NR==2{print $4*1024}')
CORB_ACT=0; [[ -d $CORBEILLE ]] && CORB_ACT=$(du -sk "$CORBEILLE" | awk '{print $1*1024}')
REPRISE=0; CORB_LIBERE=$CORB_ACT
if interrompue; then REPRISE=1; CORB_LIBERE=0; fi
CORB_NB=0; [[ -d $CORBEILLE ]] && CORB_NB=$(find "$CORBEILLE" -type f ! -name _Journal.txt ! -name ".en_cours_*" | wc -l | tr -d ' ')

h() { local x=${1//&/&amp;}; x=${x//</&lt;}; print -r -- "${x//>/&gt;}"; }
{
  print -r -- "<h1>Analyse de copie de disque</h1><p class=\"sous\">$(date '+%Y-%m-%d %H:%M') · $(h "${DISQUE_ORIGINE:t}") → $(h "${DISQUE_COPIE:t}")</p><div class=\"total\">"
  print -r -- "<div><b>$(nombre $TOTAL_FICHIERS)</b><span>fichiers à copier</span></div><div><b>$(taille $TOTAL_COPIE)</b><span>à copier</span></div>"
  print -r -- "<div><b>$(taille $TOTAL_CORB)</b><span>vers la corbeille</span></div><div><b>$(taille $LIBRE)</b><span>libres sur la copie</span></div></div>"
  print -r -- "<section><h2>Sens de la copie</h2><table>"
  print -r -- "<tr><td>Origine (jamais modifiée)</td><td>$(h "$DISQUE_ORIGINE")</td><td class=\"n\">dernière modification : $( (( RECENT_O )) && date -r $RECENT_O '+%Y-%m-%d %H:%M')</td></tr>"
  print -r -- "<tr><td>Copie (N-1)</td><td>$(h "$DISQUE_COPIE")</td><td class=\"n\">dernière modification : $( (( RECENT_C )) && date -r $RECENT_C '+%Y-%m-%d %H:%M')</td></tr>"
  print -r -- "<tr><td>Dernière copie</td><td colspan=\"2\">$( [[ -n $MARQUE_DATE ]] && print -r -- "$(date -r $MARQUE_DATE '+%Y-%m-%d %H:%M') depuis $(h "$MARQUE_ORIG")" || print 'aucune')</td></tr>"
  print -r -- "<tr><td>Vérification</td><td colspan=\"2\">✓ La copie ne contient aucun fichier plus récent que l'origine.</td></tr></table></section>"
  for a in "${AVERT[@]}"; do print -r -- "<p class=\"alerte\">⚠️ $(h "$a")</p>"; done
  cat "$TMP/sections.html"
  print -r -- "<p class=\"sous\">Rapport temporaire, supprimé à la fin du script.</p></main></body></html>"
} >> "$RAPPORT"

for a in "${AVERT[@]}"; do print ""; alerte "$a"; done
if (( TOTAL_CHANG == 0 )); then
  print ""; ok "Rien à copier : la copie est déjà identique à l'origine."
  # Seules écritures possibles sans « oui » : le témoin de reprise est retiré et la carte d'identité de la copie est mise à jour, puisque la copie est complète.
  marque_retire dossiers
  [[ $MARQUE_STATUT != terminée ]] && ecrire_marque "terminée"
  exit 0
fi
if (( TOTAL_COPIE + 500000000 > LIBRE + CORB_LIBERE )); then
  print ""; erreur "Espace insuffisant sur la copie : $(taille $TOTAL_COPIE) à copier, plus 500 Mo de marge ; $(taille $(( LIBRE + CORB_LIBERE ))) disponibles."; exit 1
fi
open "$RAPPORT" 2>/dev/null && print "" && print -r -- "  ${G}Rapport détaillé ouvert dans ton navigateur (fichier temporaire, supprimé à la fin).${N}"

# ─────────────── Confirmation 3 : lancement ───────────────
titre "Confirmation 3/3 – Lancement"
print -r -- "  ${B}${DISQUE_ORIGINE:t}  →  ${DISQUE_COPIE:t}${N}"
print -r -- "  À copier : $(nombre $TOTAL_FICHIERS) fichiers, $(taille $TOTAL_COPIE) · espace libre sur la copie : $(taille $LIBRE)"
if (( REPRISE )); then
  print -r -- "  ${J}La copie précédente n'a pas été terminée : elle va être reprise là où elle s'est arrêtée.${N}"
  print -r -- "  ${J}La corbeille ($(nombre $CORB_NB) fichiers, $(taille $CORB_ACT)) est conservée cette fois, et complétée.${N}"
elif (( CORB_NB > 0 )); then
  print -r -- "  ${J}La corbeille de la copie précédente ($(nombre $CORB_NB) fichiers, $(taille $CORB_ACT)) sera vidée définitivement.${N}"
fi
print -rn -- "${B}Tape oui pour lancer la copie${N} (toute autre réponse annule) : "
read -r rep || exit 1
[[ ${rep:l} == oui ]] || { print "Copie annulée : rien n'a été modifié."; exit 0; }

# ═══════════════════════════════ EXÉCUTION ═══════════════════════════════
# Ordre : 0. vider la corbeille de la copie précédente ; 1. mettre à la corbeille ce qui a été supprimé, et déplacer ce qui a été déplacé ; 2. copier les fichiers nouveaux et modifiés ; 3. créer ou retirer les dossiers vides ; puis tout revérifier. Seul le disque de copie est modifié.
T0=$EPOCHREALTIME
ERREURS=()
NB_CORB=0; NB_DEP=0; NB_COP=0; NB_LIENS=0
SRC=$DISQUE_ORIGINE; DST=$DISQUE_COPIE

# 0) Corbeille précédente : vidée seulement maintenant, et jamais après une copie interrompue.
if (( REPRISE )); then
  [[ -z $(find "$CORBEILLE" -type l -print -quit 2>/dev/null) ]] || { erreur "La corbeille contient un lien symbolique : par sécurité, rien n'a été fait. Vérifie $CORBEILLE."; exit 1; }
  print -r -- "Reprise : la corbeille est conservée."
  print -r -- "Reprise du $(date '+%Y-%m-%d %H:%M')" >> "$CORBEILLE/_Journal.txt"
elif [[ -d $CORBEILLE ]]; then
  print -r -- "Vidage de la corbeille précédente…"; TE=$EPOCHREALTIME
  [[ $CORBEILLE == "$DISQUE_COPIE/"?* && $CORBEILLE != */.. ]] || { erreur "Chemin de corbeille inattendu : $CORBEILLE"; exit 1; }
  supprimer "$CORBEILLE" || { erreur "Impossible de vider la corbeille : $CORBEILLE"; echec_suppression "$CORBEILLE"; print -r -- "  Supprime-la toi-même dans le Finder (Mettre à la corbeille), puis relance le script."; exit 1; }
  temps "Temps de vidage" $TE
fi
mkdir -p "$CORBEILLE" || { erreur "Impossible de créer la corbeille : $CORBEILLE"; exit 1; }
(( REPRISE )) || print -r -- "Copie du $(date '+%Y-%m-%d %H:%M') depuis « ${DISQUE_ORIGINE:t} » – fichiers retirés de la copie (vidé à la copie suivante)" > "$CORBEILLE/_Journal.txt"
marque_pose dossiers
ecrire_marque "en cours"   # le disque de copie est identifié comme copie dès maintenant, même si la copie est interrompue

# Déplace un fichier de la copie vers la corbeille, en gardant son arborescence, et l'inscrit dans _Journal.txt.
vers_corbeille() {  # vers_corbeille CHEMIN MOTIF
  local cible="$CORBEILLE/$1"
  mkdir -p "${cible:h}" || return 1
  [[ -e $cible ]] && cible="$cible.$(date +%H%M%S)"
  deplacer "$DST/$1" "$cible" || return 1
  print -r -- "$2 : $1" >> "$CORBEILLE/_Journal.txt"; (( ++NB_CORB ))
}

# 1) Suppressions et déplacements (instantanés : tout reste sur le disque de copie). Si un déplacement échoue, le fichier est simplement recopié.
: > "$TMP/copies"; TE=$EPOCHREALTIME
# Liens symboliques de la copie retirés en premier (le lien seul, jamais sa cible).
while IFS= read -r p; do
  [[ -L "$DST/$p" ]] || continue
  l=$(readlink "$DST/$p")
  if rm -f "$DST/$p"; then print -r -- "lien symbolique retiré : $p → $l" >> "$CORBEILLE/_Journal.txt"; print -r -- "$p  →  $l" >> "$TMP/j.L"; (( ++NB_LIENS ))
  else ERREURS+=("impossible de retirer le lien $p"); fi
done < "$TMP/d1.l"
find "$DST" -name '.~sauv-*' -type f -print0 2>/dev/null | while IFS= read -r -d '' p; do deverrouiller "$p"; rm -f "$p"; done
print -rn -- "  Suppressions et déplacements…"
while IFS=$SEP read -r t sz mt osz omt p p2; do
  [[ $t == D ]] && { vers_corbeille "$p" "supprimé" && print -r -- "$p" >> "$TMP/j.D" || ERREURS+=("impossible de retirer $p"); }
done < "$TMP/p1"
while IFS=$SEP read -r t sz mt osz omt p p2; do
  case $t in
    C) if [[ ! -e "$DST/$p" ]] && mkdir -p "$DST/${p:h}" 2>/dev/null && deplacer "$DST/$p2" "$DST/$p"; then (( ++NB_DEP )); print -r -- "$p2  →  $p" >> "$TMP/j.C"
       else print -r -- "1${SEP}A$SEP$sz$SEP$p" >> "$TMP/copies"
            [[ -e "$DST/$p2" ]] && { vers_corbeille "$p2" "déplacé (recopié)" && print -r -- "$p2  (déplacé vers $p, recopié)" >> "$TMP/j.D" || ERREURS+=("impossible de retirer $p2"); }; fi;;
    A|M) print -r -- "1$SEP$t$SEP$sz$SEP$p" >> "$TMP/copies";;
  esac
done < "$TMP/p1"
printf '\r\033[K%s\n' "  Suppressions et déplacements effectués"
temps "Temps des suppressions et déplacements" $TE

# 2) Copies, avec barre de progression. Chaque fichier est copié sous un nom temporaire caché (.~sauv-…), contrôlé (taille, date), puis renommé.
TOTAL=$(awk -F"$SEP" '{s+=$3} END{print s+0}' "$TMP/copies"); NBC=$(grep -c . "$TMP/copies"); FAIT=0; IC=0
if (( NBC > 0 )); then
  titre "Copie de $(nombre $NBC) fichiers ($(taille $TOTAL))"
  T1=$EPOCHREALTIME; V_T=$T1; V_O=0; VITESSE=0
  while IFS=$SEP read -r i t sz p; do
    (( ++IC ))
    barre 0 "$p"
    tmpf="$DST/${p:h}/.~sauv-${p:t}"; [[ $p != */* ]] && tmpf="$DST/.~sauv-$p"
    if ! mkdir -p "${tmpf:h}" 2>/dev/null; then ERREURS+=("dossier impossible à créer pour $p")
    elif ! copier_un "$SRC/$p" "$tmpf" $sz "$p"; then ERREURS+=("copie impossible de $p")
    else
      if [[ -e "$DST/$p" ]]; then vers_corbeille "$p" "ancienne version" || { rm -f "$tmpf"; ERREURS+=("ancienne version impossible à retirer : $p"); (( FAIT += sz )); continue; }; fi
      if deplacer "$tmpf" "$DST/$p"; then (( ++NB_COP )); print -r -- "$p" >> "$TMP/j.$t"; else ERREURS+=("copie impossible de $p"); fi
    fi
    (( FAIT += sz ))
  done < "$TMP/copies"
  barre 0 ""
  temps "Temps de copie" $T1
fi

# 3) Dossiers vides : création et retrait (les plus profonds d'abord). Un dossier absent de l'origine qui contient encore des fichiers ignorés par le script (nom avec retour à la ligne, fichier système…) n'est jamais supprimé : il est mis à la corbeille.
awk -F"$SEP" '$1=="R"{print $6}' "$TMP/p1" | while IFS= read -r p; do mkdir -p "$DST/$p" && print -r -- "$p" >> "$TMP/j.R"; done
awk -F"$SEP" '$1=="X"{print gsub(/\//,"/",$6) "\037" $6}' "$TMP/p1" | sort -t "$SEP" -k1,1nr | cut -d "$SEP" -f2- \
  | while IFS= read -r p; do
      [[ -d "$DST/$p" ]] || continue
      rm -f "$DST/$p/.DS_Store"
      if rmdir "$DST/$p" 2>/dev/null; then print -r -- "$p" >> "$TMP/j.X"
      elif vers_corbeille "$p" "dossier retiré avec des fichiers ignorés par le script (nom avec retour à la ligne, fichier système…)"; then print -r -- "$p  (mis à la corbeille : il contenait des fichiers ignorés)" >> "$TMP/j.X"
      else ERREURS+=("dossier non vide conservé : $p"); fi
    done
marque_retire dossiers

# ─────────────── Vérification finale ───────────────
titre "Vérification"
TE=$EPOCHREALTIME
# Avancement : fichiers lus sur le nombre attendu (les fichiers de l'origine, comptés deux fois : origine et copie).
UNITE=fichiers; TOTAL=$(( 2 * ns )); FAIT=0; IC=0; NBC=0; DEJA=0; T1=$EPOCHREALTIME; V_T=$T1; V_O=0; VITESSE=0
LIB="lecture des deux disques"; PREFS=("$TMP/vs1" "$TMP/vd1"); : > "$TMP/vs1.f"; : > "$TMP/vd1.f"
en_fond aff_verif lire_deux "$SRC" "$EXCL_TOUT" "$TMP/vs1" "$DST" "$EXCL_TOUT" "$TMP/vd1"
(( FAIT += $(compte) ))
TOTAL=$FAIT; barre 0 ""; UNITE=
comparer "$TMP/vs1" "$TMP/vd1" "$TMP/vp1"
nf=$(grep -c "^[AMCD]$SEP" "$TMP/vp1"); nsrc=$(grep -c . "$TMP/vs1.f"); ndst=$(grep -c . "$TMP/vd1.f")
if (( nf == 0 )); then ok "$(nombre $ndst) fichier(s) sur la copie, identique(s) à l'origine ($(nombre $nsrc))."; VERIF_OK=1
else VERIF_OK=0; alerte "$nf différence(s) entre l'origine ($(nombre $nsrc)) et la copie ($(nombre $ndst)) – fichiers modifiés pendant la copie ? Relance le script."; fi
temps "Temps de vérification" $TE
(( ${#ERREURS} == 0 && VERIF_OK )) && ecrire_marque "terminée"

# Fichier texte daté à la racine de la copie : date, résultat et liste des changements. Il remplace celui de la copie précédente.
ecrire_rapport_txt() {
  local nom="$(date +%Y-%m-%d) - Dernière sauvegarde.txt" f x n
  section() {  # section FICHIER TITRE [PRÉCISION] : liste triée par chemin
    [[ -s $1 ]] || return 0
    n=$(grep -c . "$1"); print ""; print -r -- "== $2 ($(nombre $n)) =="; [[ -n $3 ]] && print -r -- "($3)"; sort "$1"
  }
  {
    print -r -- "Dernière sauvegarde : $(date '+%Y-%m-%d à %H:%M')"
    print -r -- "Copie de « ${DISQUE_ORIGINE:t} » vers « ${DISQUE_COPIE:t} »"
    print -r -- "Origine : $DISQUE_ORIGINE (identifiant ${UUID_O:-inconnu})"
    print -r -- "Copie   : $DISQUE_COPIE (identifiant ${UUID_C:-inconnu})"
    if (( ${#ERREURS} == 0 && VERIF_OK )); then print -r -- "Résultat : réussie, la copie est identique à l'origine ($(nombre $ndst) fichiers)."
    else print -r -- "Résultat : terminée avec des avertissements (voir « Erreurs » ci-dessous). Relance le script pour terminer."; fi
    (( REPRISE )) && print -r -- "Reprise d'une copie interrompue : seuls les changements de cette dernière exécution sont listés."
    print -r -- "Copiés : $(nombre $NB_COP) · déplacés sans recopie : $(nombre $NB_DEP) · mis à la corbeille : $(nombre $NB_CORB)$( (( NB_LIENS )) && print -r -- " · liens retirés : $(nombre $NB_LIENS)") · durée totale : $(chrono $(( EPOCHREALTIME - T0 )))"
    print -r -- "Les anciennes versions et les fichiers supprimés sont dans « $CORBEILLE_NOM » jusqu'à la copie suivante."
    section "$TMP/j.A" "Ajoutés"
    section "$TMP/j.M" "Modifiés" "l'ancienne version est dans la corbeille"
    section "$TMP/j.C" "Déplacés ou renommés" "ancien emplacement  →  nouvel emplacement"
    section "$TMP/j.D" "Supprimés" "ils sont dans la corbeille"
    section "$TMP/j.R" "Dossiers créés"
    section "$TMP/j.X" "Dossiers retirés"
    section "$TMP/j.L" "Liens symboliques retirés" "lien  →  cible ; le script ne copie pas les liens"
    if (( ${#ERREURS} )); then print ""; print -r -- "== Erreurs (${#ERREURS}) =="; for x in "${ERREURS[@]}"; do print -r -- "$x"; done; fi
  } > "$DST/.~sauv-$nom" || return 1
  # Un seul fichier daté à la fois : celui de la copie précédente est retiré.
  for f in "$DST"/[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]" - Derni"*"re sauvegarde.txt"(N); do rm -f "$f"; done
  mv "$DST/.~sauv-$nom" "$DST/$nom"
}
ecrire_rapport_txt && TXT_OK=1 || TXT_OK=0

titre "Résultat"
print -r -- "  Copiés : $(nombre $NB_COP) · déplacés sans recopie : $(nombre $NB_DEP) · mis à la corbeille : $(nombre $NB_CORB)$( (( NB_LIENS )) && print -r -- " · liens retirés : $(nombre $NB_LIENS)") · durée totale : $(chrono $(( EPOCHREALTIME - T0 )))"
print -r -- "  ${G}Corbeille : $CORBEILLE (vidée à la prochaine copie)${N}"
(( TXT_OK )) && print -r -- "  ${G}Liste des changements : $DST/$(date +%Y-%m-%d) - Dernière sauvegarde.txt${N}"
if (( ${#ERREURS} )); then
  print ""; alerte "${#ERREURS} erreur(s) :"
  for e in "${ERREURS[@]:0:20}"; do print -r -- "   • $(propre "$e")"; done
  (( ${#ERREURS} > 20 )) && print -r -- "   … et $(( ${#ERREURS} - 20 )) autres"
  [[ -s $TMP/cp.err ]] && print -r -- "  ${G}Détail système : $(propre "$(tail -1 "$TMP/cp.err")")${N}"
fi
print ""
if (( ${#ERREURS} == 0 && VERIF_OK )); then print -r -- "${V}${B}✅ Copie réussie : « ${DISQUE_COPIE:t} » est identique à « ${DISQUE_ORIGINE:t} ».${N}"; exit 0
else print -r -- "${J}${B}⚠️  Copie terminée avec des avertissements : relis les lignes ci-dessus.${N}"; exit 2; fi
