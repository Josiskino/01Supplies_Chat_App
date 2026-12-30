# 01 Chat — messagerie interne 01Supplies

Application de messagerie interne destinée aux **agents logistique** et aux
**admins / superviseurs** de 01Supplies. Elle remplace les échanges WhatsApp avec
les clients pour les demandes de livraison, un canal que Meta bloque
régulièrement.

**Plateformes : Android, iOS, Windows, macOS.**

## État

Socle technique en place : architecture, thème, routage, coquille de navigation
adaptative, widgets partagés, flavors sur les quatre plateformes. La feature
messagerie reste à implémenter.

## Démarrage

Le projet utilise [FVM](https://fvm.app) et pin Flutter **3.44.2**.

```bash
fvm install
fvm flutter pub get
fvm dart run build_runner build
```

Créer les fichiers d'environnement (non versionnés, un par flavor) :

```bash
cat > .env.development <<'EOF'
BASE_URL=https://devbackend.01supplies.com
APP_ENV=development
X_API_KEY=<clé>
SOCKET_URL=https://realtimedev.01supplies.com
EOF
```

Puis lancer :

```bash
fvm flutter run --flavor development -t lib/main_development.dart
```

## Étiquette du contact (Client, Livreur, Vendeur)

Un compte peut porter plusieurs rôles. Un client devenu livreur garde `client`
en premier et reçoit `delivery` à l'activation de son compte : il est affiché
« Livreur » (`UserEntity.contactRole`). C'est un affichage seulement ; l'accès à
01 Chat dépend toujours du premier rôle (`UserEntity.role`).

## Envoyer un contact

Pièce jointe › Contact ouvre le répertoire de A à Z (`ContactPicker`) : comptes
clients, livreurs et partenaires de 01 Supplies, et personnes qui écrivent sur
Wattisend. Une étiquette dit d'où vient chacun ; la même personne n'apparaît
qu'une fois (même compte ou même numéro). L'équipe n'y est pas, même quand un
collègue a écrit sur WhatsApp ou possède une boutique
(`ContactDirectory.shareable`). Les comptes clients sont lus à la première
ouverture et gardés en mémoire seulement. Un contact sans numéro n'est pas listé.

Les numéros sans nom viennent en premier, sous `#`. Dans l'alphabet à droite,
seule la lettre affichée en haut de la liste est en violet. Toucher l'avatar
montre la photo quand le compte 01 Supplies en a une (WhatsApp n'en donne pas) ;
sinon le geste vaut un appui sur la ligne.

Un appui long commence une sélection, gardée quand on cherche ou qu'on filtre.
« Envoyer » montre alors la liste à relire : on y retire quelqu'un ou on choisit
son numéro. Il part un message par contact, dans l'ordre choisi.

Rien ne part avant « Envoyer » sur la fiche. Vers WhatsApp, c'est une vraie carte
de contact. En messagerie interne, le serveur ne garde que du texte : la carte y
voyage sous la forme `👤 Nom` puis un numéro par ligne (`ChatContact`), et l'app
la redessine. Les autres apps 01 Supplies et les anciennes versions affichent ce
texte. « Message » ouvre la conversation Wattisend de la personne si elle existe,
sinon WhatsApp.

## Transférer des messages

Choisir les destinataires ferme l'écran aussitôt. `MessageForwarder` place les
messages dans la file d'envoi de chaque conversation : ils s'y affichent tout de
suite, avec leur horloge, puis partent un par un (téléchargement du fichier
d'origine, envoi, message), même si l'agent change d'écran. Un échec reste dans
sa bulle, avec « Réessayer », sans bloquer les suivants ; une bannière le dit si
la conversation n'est pas affichée. Un message modifié ou supprimé entre-temps ne
part pas. Comme les autres envois en attente, ceux-ci sont perdus si l'app est
fermée complètement avant la fin.

## Une seule liste de discussions

Messages réunit les conversations Wattisend, support et directes dans une liste
unique, de la plus récente à la plus ancienne, sans onglets. L'origine est écrite
sur chaque ligne, devant l'heure. Recherche, filtres et épingles portent sur les
trois.

Wattisend envoie ses conversations par pages. Tant qu'il en reste, les autres
conversations plus anciennes que la dernière reçue attendent la page suivante :
sinon des lignes s'inséreraient au-dessus de ce que l'agent lit
(`mergeInboxes`). Si une source ne répond pas, une ligne le dit et les autres
restent lisibles.

Sur ordinateur, « Discussions » réunit aussi les trois ; la barre latérale garde
ses sections.

## Sons des discussions

| Son | Quand |
|---|---|
| `sent` | un message part (texte, photo, document, transfert, nouvel essai) |
| `received` | un message du contact arrive dans la discussion ouverte |
| `notice` | un message arrive ailleurs, avec le bandeau |
| `record_start` | on appuie sur le micro ; l'enregistrement commence juste après, le son n'est donc pas dans la note |
| `voice_sent` / `record_cancel` | la note vocale part / est abandonnée |
| `voice_end` | une note vocale écoutée jusqu'au bout, si aucune autre ne suit |
| `reaction` | une réaction est posée ou retirée |
| `failed` | un message n'est pas parti |

Tout passe par `ChatSounds.shared.play(...)`
(`lib/core/services/chat_sounds.dart`). Rien ne sonne pendant un appel, app en
arrière-plan, ni pour les messages arrivés pendant l'absence : la notification a
déjà sonné. Plusieurs photos envoyées ensemble font un seul son. Le réglage
« Sons des discussions » les coupe tous.

Sur Android et iOS, ils sont joués en natif (`ChatSoundPlayer.kt`,
`AppDelegate.swift`) comme sons d'interface : ils suivent le mode silencieux,
n'arrêtent pas la musique et ne touchent pas à la session audio des
enregistrements et des appels. Sur ordinateur, `audioplayers` les joue.

Les fichiers de `assets/sounds` sont dessinés par `python3 tool/generate_sounds.py` :
modifier le script, le relancer, et ne pas y copier les sons d'une autre app.

### Sonnerie des messages, app fermée

Une notification de message sonne avec la mélodie de 01 Chat, `chat_message.wav`,
dessinée par le même script pour Android (`res/raw`) et iOS (`Runner`). C'est le
téléphone qui la joue : elle suit son volume, son mode silencieux et ses réglages.
Une discussion en sourdine n'affiche rien et ne sonne donc pas ; l'image qui
complète une notification déjà affichée ne fait pas sonner une deuxième fois.

- **Android.** L'app affiche elle-même les messages, dans le canal
  `01chat_messages_v2`. Android garde le son d'un canal pour toujours : pour
  changer la mélodie, il faut un nouvel identifiant de canal
  (`push_local_notifications.dart`). Le nouveau reprend le réglage de l'ancien,
  pour ne pas refaire sonner quelqu'un qui l'avait coupé.
- **iOS.** Le serveur qui envoie nomme le son dans `aps.sound`. Wattisend envoie
  `chat_message.wav` ; l'API 01Supplies envoie encore `default`, le son du
  téléphone. Une version de l'app sans le fichier joue le son du téléphone.
- Les autres notifications (`01supplies_default`) gardent le son du téléphone.

## Conversations Wattisend (WhatsApp)

L'app écrit « Wattisend » ; « WhatsApp » reste le nom du canal du client
(fiche contact, appels, bouton « WhatsApp » d'un numéro).

| Version | API Wattisend | Accès |
|---|---|---|
| development | `https://api-dev.wattisend.com` | ouvert (`--dart-define=WATTISEND_READ_ENABLED=false` le ferme) |
| staging | — | fermé |
| production | `https://api.wattisend.com` | ouvert (`--dart-define=WATTISEND_READ_ENABLED=false` le ferme) |

Même ouvert, ces conversations n'apparaissent que pour les comptes autorisés dans Wattisend.
`POST /api/messaging/whatsapp/identity` doit répondre sur l'API 01Supplies du
même environnement.

- **En direct.** Wattisend annonce chaque changement par Socket.IO. L'app ouvre
  une nouvelle connexion à chaque retour au premier plan, et vérifie toutes les
  20 s tant qu'elle est à l'écran, au cas où une annonce se serait perdue.
  À chaque annonce, la conversation affichée est relue aussitôt ; les droits
  sont vérifiés à côté, sans retarder la lecture (Wattisend les contrôle à
  chaque demande).
- **Qui a la main.** Wattisend décide et l'annonce au web et aux téléphones en
  même temps : l'IA, l'équipe attendue, vous, ou un collègue (web ou 01 Chat).
  L'app affiche `holder`, `can_take_over` et `can_resume` sans rien déduire
  (`WhatsAppHolder`). Prendre la place de quelqu'un demande une confirmation
  et le droit de voir toute la ligne.
- **Clients à reprendre.** Quand l'IA s'est retirée et que personne n'a pris la
  main, une carte jaune reste épinglée au-dessus de la liste
  (`WaitingCustomers`), l'attente la plus longue d'abord, quels que soient le
  filtre, la recherche et les pages lues : la première page de Wattisend les
  donne à part, sous `waiting`. Lire la conversation ne suffit pas, il faut la
  prendre ou la rendre à l'IA. Dans la liste, la durée d'attente remplace
  l'heure. Ce jaune ne dit rien d'autre dans l'app.
- **Qui a écrit.** Comme dans la messagerie interne, chaque bulle de l'équipe
  porte le nom de l'agent, ou « IA Wattisend » ; le client ne le voit pas. Le nom
  se saisit dans Wattisend (Intégrations partenaires › Modifier). S'il manque,
  `WattisendSession` y met le prénom et le nom du compte connecté
  (`POST /connect/me`) ; sans nom, l'adresse e-mail s'affiche. « Équipe » :
  message écrit sur le téléphone de la ligne, ou auteur inconnu.
- **Boutons, listes et liens.** Ils viennent du champ `interactive` de chaque
  message et s'affichent en bas de la bulle, comme chez le client. Seuls les
  liens et les listes s'ouvrent.
- **Fichiers.** WhatsApp n'accepte qu'un modèle approuvé quand le client n'a pas
  écrit depuis 24 h : le menu des pièces jointes le dit et grise le reste.

- **Stickers.** L'icône à gauche du champ remplace le clavier par un panneau
  (emojis, stickers favoris de l'agent), à la même hauteur ; « Créer »
  en fait un avec une photo. Toucher un sticker de la conversation l'ajoute aux
  favoris ou l'en retire. Wattisend garde les favoris (`/connect/stickers`) :
  ils suivent l'agent d'un téléphone à l'autre, avec une copie sur l'appareil.
- **Non lus.** Le total vient de Wattisend et il est commun à l'équipe. Ouvrir
  une conversation le remet à zéro, sans prendre la main, sauf si un collègue la
  tient. L'app retient aussi le total déjà vu : le badge ne compte que ce qui
  est arrivé depuis.
- **Notifications.** Wattisend les envoie lui-même, par le projet Firebase de
  l'app. `WhatsAppPhone` lui donne le jeton du téléphone dès que l'accès est
  ouvert et le retire à la déconnexion. Une seule notification par conversation,
  avec les derniers messages : texte, « 📷 Photo », « 🎤 Message vocal », etc.
  Sur Android la photo elle-même s'affiche dès qu'elle est téléchargée
  (`push_picture.dart`). Sur iOS seul le texte s'affiche : montrer l'image
  demanderait une Notification Service Extension. Ouvrir la conversation retire
  la notification ; une conversation en sourdine n'en reçoit pas.
- **Appels entrants.** Un client qui appelle le numéro WhatsApp sonne sur tous les
  appareils des agents qui peuvent répondre ; le premier qui répond le prend.
  `WhatsAppIncoming` suit le champ `ringing` de la première page des
  conversations, affiche le bandeau (`WhatsAppIncomingHost`) et garde l'appel
  répondu, même sans écran. « Ignorer » ne coupe que cet appareil : le client
  sonne toujours chez les collègues. Wattisend annonce l'appel par Firebase
  (`whatsapp.call`) puis sa fin (`whatsapp.call.over`).
  - Android : l'appel sonne comme un appel du téléphone, app fermée ou écran
    verrouillé (`SystemPhoneCalls`), et un appel manqué rejoint la notification
    du client.
    Tout appel en cours, reçu ou passé, est aussi un appel du téléphone
    (`CarriedCall`) : il continue derrière une autre application et se raccroche
    depuis la barre de statut.
  - iPhone : l'écran d'appel du système aussi, app fermée ou téléphone
    verrouillé. Wattisend envoie un push VoIP directement à Apple ;
    `AppDelegate.swift` fait sonner, Dart répond. `WhatsAppPhone` lui donne le
    jeton VoIP avec celui de Firebase. Si Apple refuse, une notification sonne
    28 s (`ios/Runner/whatsapp_call.wav`). Le simulateur n'a pas d'écran
    d'appel : bandeau et sonnerie de l'app.
  - Mac et Windows : la sonnerie et l'alerte des appels d'assistance.

## Documentation

Architecture, conventions et pièges connus : [`CLAUDE.md`](CLAUDE.md).
