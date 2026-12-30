// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get appTitle => '01 Chat';

  @override
  String get appTagline => 'Messagerie interne logistique';

  @override
  String get navConversations => 'Messages';

  @override
  String get navCalls => 'Appels';

  @override
  String get navContacts => 'Contacts';

  @override
  String get navSettings => 'Réglages';

  @override
  String get conversationsTitle => 'Conversations';

  @override
  String get conversationsEmptyTitle => 'Aucune conversation';

  @override
  String get conversationsEmptyMessage =>
      'Les demandes des clients apparaîtront ici.';

  @override
  String get callsTitle => 'Appels';

  @override
  String get callsEmptyTitle => 'Aucun appel';

  @override
  String get callsEmptyMessage =>
      'L\'historique de vos appels s\'affichera ici.';

  @override
  String get contactsTitle => 'Contacts';

  @override
  String get contactsEmptyTitle => 'Aucun contact';

  @override
  String get contactsEmptyMessage =>
      'Livreurs, vendeurs et clients s\'afficheront ici.';

  @override
  String get accountTitle => 'Réglages';

  @override
  String get settingsTitle => 'Réglages';

  @override
  String get themeLabel => 'Thème';

  @override
  String get themeSystem => 'Système';

  @override
  String get themeLight => 'Clair';

  @override
  String get themeDark => 'Sombre';

  @override
  String get languageLabel => 'Langue';

  @override
  String get languageFrench => 'Français';

  @override
  String get languageEnglish => 'Anglais';

  @override
  String get signIn => 'Se connecter';

  @override
  String get signOut => 'Se déconnecter';

  @override
  String get emailLabel => 'Adresse e-mail';

  @override
  String get passwordLabel => 'Mot de passe';

  @override
  String get loginTitle => 'Connexion';

  @override
  String get loginSubtitle =>
      'Espace réservé à l\'équipe logistique 01Supplies';

  @override
  String get forgotPassword => 'Mot de passe oublié ?';

  @override
  String get retry => 'Réessayer';

  @override
  String get cancel => 'Annuler';

  @override
  String get confirm => 'Confirmer';

  @override
  String get search => 'Rechercher';

  @override
  String get loading => 'Chargement…';

  @override
  String get errorGeneric => 'Une erreur est survenue.';

  @override
  String get errorNetwork =>
      'Connexion impossible. Vérifiez votre réseau et réessayez.';

  @override
  String get refreshFailed => 'Actualisation impossible. Réessayez.';

  @override
  String unreadCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count messages non lus',
      one: '1 message non lu',
      zero: 'Aucun message non lu',
    );
    return '$_temp0';
  }

  @override
  String get callsEmptyMessageAgent =>
      'Les appels reçus et vos rappels apparaîtront ici.';

  @override
  String get callsMissedEmptyTitle => 'Aucun appel manqué';

  @override
  String get callsUnavailableTitle => 'Appels indisponibles';

  @override
  String get callsUnavailableMessage =>
      'Les appels au support ne sont pas activés.';

  @override
  String get callsFilterAll => 'Tous';

  @override
  String get callsFilterMissed => 'Manqués';

  @override
  String get callsMicrophoneRequired =>
      'Autorisez le microphone pour passer et recevoir des appels.';

  @override
  String get callsAllowMicrophone => 'Autoriser le microphone';

  @override
  String get callsMicrophoneDialogTitle => 'Accès au microphone';

  @override
  String get callsMicrophoneDialogMessage =>
      '01 Chat utilise le microphone uniquement pendant les appels. Autorisez l’accès pour répondre et rappeler.';

  @override
  String get callsMicrophoneDialogContinue => 'Continuer';

  @override
  String get availabilityLabel => 'Statut d\'appel';

  @override
  String get availabilityAvailable => 'Disponible';

  @override
  String get availabilityPaused => 'En pause';

  @override
  String get availabilityBusy => 'En appel';

  @override
  String get availabilityOffline => 'Hors ligne';

  @override
  String get availabilityAvailableHint =>
      'Vous recevez les appels des clients.';

  @override
  String get availabilityPausedHint => 'Vous ne recevez plus d\'appels.';

  @override
  String get availabilityBusyHint =>
      'Les nouveaux appels vont à vos collègues.';

  @override
  String get availabilityOfflineHint => 'Service d\'appels non joignable.';

  @override
  String incomingCallsTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count appels entrants',
      one: 'Appel entrant',
    );
    return '$_temp0';
  }

  @override
  String get incomingCallAccept => 'Répondre';

  @override
  String get incomingCallDecline => 'Refuser';

  @override
  String incomingCallWaiting(String duration) {
    return 'Attend depuis $duration';
  }

  @override
  String waitingCustomers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count clients attendent l’équipe',
      one: 'Un client attend l’équipe',
    );
    return '$_temp0';
  }

  @override
  String waitingMinutes(int count) {
    return '$count min';
  }

  @override
  String waitingHours(int count) {
    return '$count h';
  }

  @override
  String waitingDays(int count) {
    return '$count j';
  }

  @override
  String waitingSemantics(String wait) {
    return 'Attend l’équipe depuis $wait';
  }

  @override
  String get waitingAnswer => 'Répondre';

  @override
  String callsWaitingQueue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count appels en attente',
      one: '1 appel en attente',
    );
    return '$_temp0';
  }

  @override
  String callDurationSeconds(int seconds) {
    return '$seconds s';
  }

  @override
  String callDurationMinutes(int minutes, int seconds) {
    return '$minutes min $seconds s';
  }

  @override
  String get callRoleClient => 'Client';

  @override
  String get callRoleDriver => 'Livreur';

  @override
  String get callRoleVendor => 'Vendeur';

  @override
  String get callStatusRinging => 'Sonnerie…';

  @override
  String get callStatusIncomingRinging => 'Entrant · sonnerie';

  @override
  String get callStatusInProgress => 'En cours';

  @override
  String get callStatusIncomingInProgress => 'Entrant · en cours';

  @override
  String get callStatusDeclined => 'Refusé';

  @override
  String get callStatusCancelled => 'Annulé';

  @override
  String get callStatusNoAnswer => 'Sans réponse';

  @override
  String get callStatusMissed => 'Manqué';

  @override
  String get callStatusAnswered => 'Répondu';

  @override
  String get callStatusUnavailable => 'Support indisponible';

  @override
  String get callStatusEnded => 'Terminé';

  @override
  String get callStatusIncomingEnded => 'Entrant · terminé';

  @override
  String callOutgoing(String status) {
    return 'Sortant · $status';
  }

  @override
  String callAnsweredBy(String name) {
    return 'Répondu par $name';
  }

  @override
  String callStartedBy(String name) {
    return 'Lancé par $name';
  }

  @override
  String get callEndReasonEndedByYou => 'Vous avez raccroché';

  @override
  String get callEndReasonEndedByPeer => 'Raccroché par l\'interlocuteur';

  @override
  String get callEndReasonPeerLeft => 'Interlocuteur déconnecté';

  @override
  String get callEndReasonAudioFailed => 'Échec de la connexion audio';

  @override
  String get callEndReasonNetwork => 'Coupure réseau';

  @override
  String get callEndReasonTimeout => 'Personne n\'a répondu à temps';

  @override
  String get callEndReasonNoAgent => 'Aucun agent disponible';

  @override
  String get callEndReasonDeclined => 'Refusé';

  @override
  String get callEndReasonCancelled => 'Raccroché par l\'appelant';

  @override
  String get callEndReasonServerRestart => 'Redémarrage du service';

  @override
  String get callEndReasonOtherDevice => 'Pris sur un autre appareil';

  @override
  String get callEndReasonRevoked => 'Accès révoqué';

  @override
  String get callEndReasonMicrophone => 'Microphone indisponible';

  @override
  String get callDirectionIncoming => 'Entrant';

  @override
  String get callDirectionOutgoing => 'Sortant';

  @override
  String get callsYesterday => 'Hier';

  @override
  String get callsByYou => 'Vous';

  @override
  String get callCallback => 'Rappeler';

  @override
  String get callCallbackTooltip => 'Appeler';

  @override
  String get callOpenConversation => 'Ouvrir la conversation';

  @override
  String get callMinimize => 'Réduire';

  @override
  String get callNoActive => 'Aucun appel en cours';

  @override
  String get callPlacing => 'Appel en cours…';

  @override
  String get callIncomingAudio => 'Appel audio entrant';

  @override
  String get callConnecting => 'Connexion audio…';

  @override
  String get callMute => 'Couper le micro';

  @override
  String get callUnmute => 'Activer le micro';

  @override
  String get callSpeaker => 'Haut-parleur';

  @override
  String get callEarpiece => 'Écouteur';

  @override
  String get callAudioBluetooth => 'Bluetooth';

  @override
  String get callAudioHeadset => 'Casque';

  @override
  String get callPeerMuted => 'Son micro est coupé';

  @override
  String get callHangUp => 'Raccrocher';

  @override
  String get callHealthLocalPoor => 'Votre connexion est instable';

  @override
  String get callHealthRemotePoor =>
      'La connexion de votre interlocuteur est instable';

  @override
  String get callHealthReconnecting => 'Reconnexion audio…';

  @override
  String get callSupportBrand => 'Support 01Supplies';

  @override
  String get callOpen => 'Ouvrir l\'appel';

  @override
  String get callErrorUnauthorized =>
      'Session d\'appel expirée. Reconnectez-vous.';

  @override
  String get callErrorForbidden => 'Action non autorisée sur cet appel.';

  @override
  String get callErrorUnavailable =>
      'Service d\'appels indisponible pour le moment.';

  @override
  String get callErrorBusy => 'Vous êtes déjà en appel.';

  @override
  String get callErrorAlreadyTaken => 'Un collègue a déjà pris cet appel.';

  @override
  String get callErrorNotFound => 'Cet appel n\'existe plus.';

  @override
  String get callErrorNotAccepted => 'L\'appel n\'a pas encore été accepté.';

  @override
  String get callErrorNetwork =>
      'Connexion au service d\'appels impossible. Vérifiez votre réseau.';

  @override
  String get callErrorAudio => 'La connexion audio a échoué.';

  @override
  String get callErrorDisabled => 'Les appels sont temporairement désactivés.';

  @override
  String get callErrorRateLimited =>
      'Trop de tentatives. Patientez quelques secondes.';

  @override
  String get callErrorOtherDevice => 'Appel pris sur un autre appareil';

  @override
  String get callErrorGeneric => 'L\'appel a échoué.';

  @override
  String callNotificationTitle(String name) {
    return 'Appel entrant · $name';
  }

  @override
  String get callRingtoneMute => 'Couper la sonnerie';

  @override
  String get callRingtoneUnmute => 'Activer la sonnerie';

  @override
  String chatOrderNumber(String number) {
    return 'Commande $number';
  }

  @override
  String inboxOrderNumber(String number) {
    return '($number)';
  }

  @override
  String get inboxTicketUnclaimed => 'Non assignée';

  @override
  String get inboxTicketMine => 'Vous';

  @override
  String get inboxTicketAssigned => 'Assignée';

  @override
  String inboxTicketAssignedTo(String name) {
    return 'Assignée à $name';
  }

  @override
  String get inboxEmpty => 'Aucune conversation';

  @override
  String get supportCaseTitle => 'Dossier support';

  @override
  String get supportCaseAssigned => 'Responsable';

  @override
  String get supportCaseOpen => 'Ouvert';

  @override
  String get supportCaseInProgress => 'En cours';

  @override
  String get supportCaseResolved => 'Résolu';

  @override
  String get supportCaseClosed => 'Clos';

  @override
  String get supportCaseStatus => 'Statut';

  @override
  String get supportCaseChange => 'Changer le statut';

  @override
  String supportCaseChangeBody(String status) {
    return 'Passer ce dossier au statut « $status » ? Le client sera averti.';
  }

  @override
  String get supportCaseChangeConfirm => 'Confirmer';

  @override
  String get supportCaseAssign => 'Attribuer à un collègue';

  @override
  String get supportCaseAssignConfirm => 'Attribuer';

  @override
  String supportCaseAssignBody(String name) {
    return 'Confier ce dossier à $name ? Cette personne sera seule responsable du dossier. L’agent précédent perdra sa place dans la discussion.';
  }

  @override
  String get supportCaseNoAgent => 'Aucun collègue disponible';

  @override
  String get supportCaseSearch => 'Rechercher un collègue';

  @override
  String get supportCaseBack => 'Retour au dossier';

  @override
  String get supportCaseOrder => 'Commande liée';

  @override
  String get supportCaseOrderDetails => 'Voir la commande';

  @override
  String get supportCaseTotal => 'Total';

  @override
  String get supportCaseOrderPending => 'En attente';

  @override
  String get supportCaseOrderConfirmed => 'Confirmée';

  @override
  String get supportCaseOrderPreparing => 'En préparation';

  @override
  String get supportCaseOrderReady => 'Prête';

  @override
  String get supportCaseOrderPickedUp => 'Récupérée';

  @override
  String get supportCaseOrderTransit => 'En livraison';

  @override
  String get supportCaseOrderDelivered => 'Livrée';

  @override
  String get supportCaseOrderCancelled => 'Annulée';

  @override
  String get supportCaseUnavailable => 'Impossible de charger le dossier.';

  @override
  String get supportCaseOrderUnavailable =>
      'Détails de la commande indisponibles.';

  @override
  String get supportCaseDirectoryUnavailable =>
      'Impossible de charger les collègues.';

  @override
  String get supportCaseSaveFailed =>
      'Modification impossible. Actualise le dossier avant de réessayer.';

  @override
  String get supportCaseDenied =>
      'Ton compte ne dispose pas des droits nécessaires.';

  @override
  String get supportCaseStale =>
      'Ce dossier a changé. Vérifie les informations avant de réessayer.';

  @override
  String get supportCaseRefresh => 'Actualiser le dossier';

  @override
  String get supportCaseClose => 'Fermer la fiche';

  @override
  String get supportCaseAdmin => 'Administration';

  @override
  String get supportCaseSupport => 'Support';

  @override
  String get supportCaseSuperAdmin => 'Super-administration';

  @override
  String get inboxToolsAll => 'Toutes';

  @override
  String get inboxToolsUnread => 'Non lues';

  @override
  String get inboxToolsUnclaimed => 'Non assignées';

  @override
  String get inboxToolsMine => 'À moi';

  @override
  String get inboxToolsArchived => 'Archivées';

  @override
  String get inboxToolsMuted => 'En sourdine';

  @override
  String get inboxToolsDrafts => 'Brouillons';

  @override
  String get inboxToolsFilters => 'Filtrer les discussions';

  @override
  String get inboxToolsArchive => 'Archiver';

  @override
  String get inboxToolsUnarchive => 'Désarchiver';

  @override
  String get inboxToolsMarkRead => 'Marquer comme lu';

  @override
  String get inboxToolsMarkUnread => 'Marquer comme non lu';

  @override
  String get inboxToolsMute => 'Mettre en sourdine';

  @override
  String get inboxToolsUnmute => 'Réactiver les notifications';

  @override
  String get inboxToolsRemove => 'Retirer de ma liste';

  @override
  String get inboxToolsRemoveTitle => 'Retirer de ma liste ?';

  @override
  String get inboxToolsRemoveBody =>
      'Les discussions seront masquées sur cet appareil et réapparaîtront au prochain message. Les messages resteront accessibles aux autres participants.';

  @override
  String get inboxToolsConfirmRemove => 'Retirer';

  @override
  String get inboxToolsSelect => 'Sélectionner';

  @override
  String get inboxToolsSelectAll => 'Tout sélectionner';

  @override
  String get inboxToolsSelectNone => 'Tout désélectionner';

  @override
  String inboxToolsSelection(int count) {
    return 'Sélection ($count)';
  }

  @override
  String get inboxToolsActions => 'Autres actions';

  @override
  String get inboxToolsNoResults => 'Aucune discussion trouvée';

  @override
  String get inboxToolsClearFilters => 'Effacer les filtres';

  @override
  String get inboxToolsDraft => 'Brouillon';

  @override
  String get inboxToolsTyping => 'écrit…';

  @override
  String get inboxToolsSaveFailed =>
      'Impossible d’enregistrer cette modification sur cet appareil.';

  @override
  String inboxToolsArchivedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count discussions archivées',
      one: 'Discussion archivée',
    );
    return '$_temp0';
  }

  @override
  String inboxToolsUnarchivedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count discussions désarchivées',
      one: 'Discussion désarchivée',
    );
    return '$_temp0';
  }

  @override
  String get inboxToolsUndo => 'Annuler';

  @override
  String get inboxToolsReadFailed =>
      'Certaines discussions n’ont pas pu être marquées comme lues. Réessaie.';

  @override
  String get inboxToolsSearch => 'Rechercher dans tous les messages';

  @override
  String get inboxToolsUnavailable => 'Discussions indisponibles';

  @override
  String get inboxPin => 'Épingler';

  @override
  String get inboxUnpin => 'Désépingler';

  @override
  String get inboxPinnedConversation => 'Discussion épinglée';

  @override
  String get inboxPinnedSection => 'Épinglées';

  @override
  String get inboxPinnedEmpty => 'Aucune discussion épinglée';

  @override
  String get threadToolsSearch => 'Rechercher';

  @override
  String get threadToolsFind => 'Rechercher dans la discussion';

  @override
  String get threadToolsDate => 'Rechercher par date';

  @override
  String get threadToolsRecent =>
      'Messages enregistrés sur cet appareil. Ouvrez une discussion pour rechercher plus loin.';

  @override
  String get threadToolsPrevious => 'Plus ancien';

  @override
  String get threadToolsNext => 'Plus récent';

  @override
  String get threadToolsOlder => 'Chercher plus loin';

  @override
  String get threadToolsEmpty => 'Aucun résultat';

  @override
  String get threadToolsMissing =>
      'Message introuvable dans l’historique accessible.';

  @override
  String get threadToolsBottom => 'Aller au dernier message';

  @override
  String get threadToolsUnread => 'Messages non lus';

  @override
  String get threadToolsHistoryError => 'Historique indisponible. Réessayer';

  @override
  String get threadToolsAll => 'Tout';

  @override
  String get threadToolsChats => 'Discussions';

  @override
  String get threadToolsPhotos => 'Photos';

  @override
  String get threadToolsVideos => 'Vidéos';

  @override
  String get threadToolsLocations => 'Positions';

  @override
  String get threadToolsVoice => 'Vocaux';

  @override
  String get threadToolsDocuments => 'Documents';

  @override
  String get threadToolsLinks => 'Liens';

  @override
  String get threadToolsFavorites => 'Favoris';

  @override
  String get threadToolsStar => 'Ajouter aux favoris';

  @override
  String get threadToolsUnstar => 'Retirer des favoris';

  @override
  String get threadToolsPin => 'Épingler pour moi';

  @override
  String get threadToolsUnpin => 'Désépingler';

  @override
  String get threadToolsPinned => 'Message épinglé';

  @override
  String get threadToolsInfo => 'Infos du message';

  @override
  String get threadToolsSent => 'Envoyé';

  @override
  String get threadToolsDelivered => 'Distribué';

  @override
  String get threadToolsRead => 'Lu';

  @override
  String get threadToolsForwarded => 'Transféré';

  @override
  String get threadToolsProfile => 'Voir le contact';

  @override
  String get threadToolsMedia => 'Médias, liens et documents';

  @override
  String get threadToolsRefresh => 'Actualiser la discussion';

  @override
  String get threadToolsUnmute => 'Réactiver les notifications';

  @override
  String get threadToolsMute => 'Mettre en sourdine';

  @override
  String get threadToolsSave => 'Enregistrer';

  @override
  String get threadToolsFailed => 'Action impossible. Réessayez.';

  @override
  String get threadToolsOrders => 'Commandes liées';

  @override
  String get threadToolsCopy => 'Copier';

  @override
  String get threadToolsCopied => 'Copié';

  @override
  String get threadToolsTicket => 'Gérer la demande';

  @override
  String get threadToolsNote => 'Note privée';

  @override
  String get threadToolsPrivate =>
      'Uniquement sur cet appareil et pour ce compte. Invisible du client et des autres agents.';

  @override
  String get threadToolsReminder => 'Programmer un rappel';

  @override
  String get threadToolsClearReminder => 'Annuler le rappel';

  @override
  String get threadToolsReminderBody =>
      'Une discussion est à suivre. Ouvrez 01 Chat.';

  @override
  String get threadToolsReminderSet => 'Rappel programmé';

  @override
  String get threadToolsReminderError =>
      'Choisissez une date future et vérifiez les autorisations de notification.';

  @override
  String get threadToolsLastPosition => 'Dernière position';

  @override
  String get threadToolsLive => 'Position en direct';

  @override
  String get threadToolsLiveConfirm =>
      'Pendant 15 minutes, ce message sera actualisé si vous vous déplacez. Le partage s’arrête en quittant la discussion ou en arrière-plan. La dernière position restera visible.';

  @override
  String get threadToolsStop => 'Arrêter';

  @override
  String get threadToolsLiveActive => 'Partage de position en cours';

  @override
  String get threadToolsLiveFailed =>
      'Partage interrompu. La dernière position envoyée reste visible.';

  @override
  String get threadToolsReply => 'Répondre';

  @override
  String get threadToolsEdit => 'Modifier';

  @override
  String get threadToolsDelete => 'Supprimer';

  @override
  String get threadToolsMore => 'Plus d’options';

  @override
  String get threadToolsSaveFailed =>
      'Impossible d’enregistrer sur cet appareil.';

  @override
  String get threadToolsAgent => 'Agent assigné';

  @override
  String get inboxChatUnavailable =>
      'Support et messages directs indisponibles · Toucher pour réessayer';

  @override
  String get inboxWattisendOffline =>
      'Wattisend hors connexion · Toucher pour réessayer';

  @override
  String get inboxSupportTab => 'Support';

  @override
  String get inboxDirectTab => 'Direct';

  @override
  String get inboxUnreadMessages => 'Messages non lus';

  @override
  String get inboxSearchHint => 'Rechercher une conversation';

  @override
  String get inboxRoleClient => 'Client';

  @override
  String get inboxRoleDelivery => 'Livreur';

  @override
  String get inboxRoleVendor => 'Vendeur';

  @override
  String get composeToolsReminderChannel => 'Rappels de suivi';

  @override
  String get composeToolsReminderShort => 'Dans 15 minutes';

  @override
  String get composeToolsReminderHour => 'Dans une heure';

  @override
  String get composeToolsReminderTomorrow => 'Demain à 9 h';

  @override
  String get composeToolsReminderCustom => 'Choisir une date et une heure';

  @override
  String get composeToolsReminderCleared => 'Rappel annulé';

  @override
  String get composeToolsReminderPermission =>
      'Autorisez les notifications de 01 Chat dans les réglages de votre téléphone.';

  @override
  String get composeToolsReminderUnavailable =>
      'Les rappels sont disponibles sur Android et iOS.';

  @override
  String get composeToolsMenu => 'Émojis et mise en forme';

  @override
  String get composeToolsQuick => 'Réponses rapides';

  @override
  String get composeToolsBold => 'Gras';

  @override
  String get composeToolsItalic => 'Italique';

  @override
  String get composeToolsStrike => 'Barré';

  @override
  String get composeToolsHelloKey => '/bonjour';

  @override
  String get composeToolsHello => 'Bonjour, comment puis-je vous aider ?';

  @override
  String get composeToolsOrderKey => '/commande';

  @override
  String get composeToolsOrder =>
      'Pouvez-vous me communiquer votre numéro de commande, s’il vous plaît ?';

  @override
  String get composeToolsAddressKey => '/adresse';

  @override
  String get composeToolsAddress =>
      'Pouvez-vous préciser votre adresse et partager un point de repère pour la livraison ?';

  @override
  String get composeToolsDelayKey => '/delai';

  @override
  String get composeToolsDelay =>
      'Désolé pour l’attente. Je vérifie où en est votre commande et je reviens vers vous.';

  @override
  String get composeToolsThanksKey => '/merci';

  @override
  String get composeToolsThanks => 'Merci pour votre retour. Bonne journée !';

  @override
  String get composeToolsContact => 'Contact';

  @override
  String get composeToolsNoContact => 'Aucun contact à envoyer';

  @override
  String get contactCardTitle => 'Envoyer un contact';

  @override
  String get contactCardChooseNumber => 'Choisissez le numéro à envoyer';

  @override
  String get contactCardMessage => 'Message';

  @override
  String get contactCardCall => 'Appeler';

  @override
  String contactCardSelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count contacts',
      one: '$count contact',
    );
    return '$_temp0';
  }

  @override
  String contactCardSendCount(int count) {
    return 'Envoyer ($count)';
  }

  @override
  String contactCardRemove(String name) {
    return 'Retirer $name';
  }

  @override
  String contactCardNumbers(int count) {
    return '$count numéros';
  }

  @override
  String get composeToolsLive => 'Position en direct';

  @override
  String get composeToolsScan => 'Scanner en PDF';

  @override
  String get composeToolsScanFailed =>
      'Impossible de préparer le PDF. Reprenez la photo.';

  @override
  String get composeToolsScanning => 'Préparation du PDF…';

  @override
  String get composeToolsPreview => 'Aperçu';

  @override
  String get composeToolsPhotoQuality => 'Qualité des photos';

  @override
  String get composeToolsOriginal => 'Haute qualité';

  @override
  String get composeToolsStandard => 'Économie de données';

  @override
  String get composeToolsOriginalDescription =>
      'Photos originales ou retouchées en haute résolution';

  @override
  String get composeToolsStandardDescription =>
      'Réduire les grandes photos à 1 280 px';

  @override
  String get composeToolsCaption => 'Ajouter une légende';

  @override
  String get composeToolsComment => 'Ajouter un commentaire';

  @override
  String get composeToolsAddComment => 'Ajouter un commentaire au transfert';

  @override
  String get chatAttachTitle => 'Joindre';

  @override
  String get chatAttachPhotoLibrary => 'Photothèque';

  @override
  String get chatAttachCamera => 'Prendre une photo';

  @override
  String get chatMessageDeleted => 'Message supprimé';

  @override
  String get chatMessageEdited => 'Modifié';

  @override
  String get callTraceVoice => 'Appel vocal';

  @override
  String get callTraceMissed => 'Appel vocal manqué';

  @override
  String get callTraceCallBack => 'Touchez pour rappeler';

  @override
  String get chatAttachDocument => 'Document';

  @override
  String get chatAttachVideo => 'Vidéo';

  @override
  String get chatVideoOpenAction => 'Lire la vidéo';

  @override
  String get chatVideoUnsupported =>
      'Choisissez une vidéo MP4, MOV, MPEG, AVI, WebM ou MKV.';

  @override
  String get chatShowMore => 'Voir plus';

  @override
  String get chatShowLess => 'Voir moins';

  @override
  String get chatGoogleMaps => 'Google Maps';

  @override
  String get chatPhoneWhatsApp => 'WhatsApp';

  @override
  String get chatPhoneDialer => 'Téléphone';

  @override
  String get chatLinkOpenFailed => 'Impossible d’ouvrir ce lien.';

  @override
  String get chatAttachChooseImages => 'Choisir des images';

  @override
  String get chatAttachChooseDocument => 'Choisir un document';

  @override
  String get chatDocumentTypeGroup => 'Documents';

  @override
  String get chatDocumentSave => 'Enregistrer une copie…';

  @override
  String get chatDocumentOpenAction => 'Ouvrir le document';

  @override
  String chatDocumentDownloading(int percent) {
    return 'Téléchargement… $percent %';
  }

  @override
  String chatDocumentUploading(int percent) {
    return 'Envoi… $percent %';
  }

  @override
  String get chatDocumentUnavailable => 'Fichier indisponible';

  @override
  String get chatDocumentRetry => 'Réessayer';

  @override
  String get chatDocumentDownloadFailed =>
      'Téléchargement impossible. Vérifiez votre connexion et réessayez.';

  @override
  String get chatDocumentExpired => 'Le lien du fichier a expiré. Réessayez.';

  @override
  String get chatDocumentNoViewer =>
      'Aucune application ne peut ouvrir ce fichier.';

  @override
  String get chatDocumentStorageFailed =>
      'Impossible d’enregistrer le fichier sur cet appareil.';

  @override
  String get chatDocumentSaved => 'Copie enregistrée.';

  @override
  String get chatMediaSavedToGallery => 'Enregistré dans vos photos.';

  @override
  String get chatGalleryDenied =>
      'Autorisez 01 Chat à ajouter des photos dans les Réglages, puis réessayez.';

  @override
  String get chatImageSave => 'Télécharger l’image';

  @override
  String get chatImageRetry => 'Télécharger';

  @override
  String get settingsAutoSavePhotos => 'Enregistrer les photos reçues';

  @override
  String get settingsDiscussionSounds => 'Sons des discussions';

  @override
  String profilePhotoViewLabel(String name) {
    return 'Voir la photo de profil de $name';
  }

  @override
  String get profilePhotoUnavailable => 'Photo indisponible';

  @override
  String get profilePhotoRoleDriver => 'Livreur';

  @override
  String get profilePhotoRoleClient => 'Client';

  @override
  String get profilePhotoRoleSupport => 'Support';

  @override
  String get profilePhotoRoleVendor => 'Vendeur';

  @override
  String chatDocumentTooLarge(int max) {
    return 'Ce fichier dépasse $max Mo, la taille maximale autorisée.';
  }

  @override
  String get chatDocumentEmpty => 'Ce fichier est vide.';

  @override
  String get chatDocumentUnsupported =>
      'Format non pris en charge. Formats acceptés : PDF, Word, Excel, PowerPoint, TXT et CSV.';

  @override
  String get chatDocumentSendFailed =>
      'Envoi du document impossible. Réessayez.';

  @override
  String get chatDocumentPickFailed => 'Impossible d’accéder aux fichiers.';

  @override
  String get chatFileSizeBytes => 'o';

  @override
  String get chatFileSizeKb => 'Ko';

  @override
  String get chatFileSizeMb => 'Mo';

  @override
  String get voiceToolsRecord => 'Enregistrer une note vocale';

  @override
  String get voiceToolsDiscard => 'Supprimer l’enregistrement';

  @override
  String get voiceToolsStopped => 'Enregistrement interrompu. Réessayez.';

  @override
  String get voiceToolsFailed =>
      'Impossible d’enregistrer la note vocale. Réessayez.';

  @override
  String get voiceToolsPermission =>
      'Autorisez le microphone pour enregistrer une note vocale.';

  @override
  String get voiceToolsTooShort =>
      'Note trop courte. Enregistrez au moins une seconde.';

  @override
  String get voiceToolsSlideCancel => 'Glisser pour annuler';

  @override
  String get voiceToolsLock => 'Verrouiller';

  @override
  String get voiceToolsPause => 'Suspendre l’enregistrement';

  @override
  String get voiceToolsResume => 'Reprendre l’enregistrement';

  @override
  String get voiceToolsReview => 'Terminer et écouter';

  @override
  String get voiceToolsSend => 'Envoyer la note vocale';

  @override
  String get voiceToolsSpeed => 'Vitesse de lecture';

  @override
  String get voiceToolsSpeedOneHalf => '1,5×';

  @override
  String get voiceToolsSpeedNormal => '1×';

  @override
  String get voiceToolsSpeedDouble => '2×';

  @override
  String get voiceToolsNote => 'Note vocale';

  @override
  String get voiceToolsStop => 'Fermer le lecteur';

  @override
  String get voiceToolsUnavailable => 'Audio indisponible';

  @override
  String get voiceToolsRetry => 'Réessayer la lecture';

  @override
  String get voiceToolsPauseAudio => 'Mettre en pause';

  @override
  String get voiceToolsPlayAudio => 'Lire la note vocale';

  @override
  String get voiceToolsTranscribe => 'Transcrire';

  @override
  String get voiceToolsHide => 'Masquer';

  @override
  String get voiceToolsShow => 'Afficher la transcription';

  @override
  String get voiceToolsWorking => 'Transcription sur l’appareil…';

  @override
  String get voiceToolsTranscriptFailed =>
      'Transcription indisponible sur cet appareil.';

  @override
  String get voiceToolsTranscriptLabel => 'Transcription automatique';

  @override
  String get voiceToolsModelTitle => 'Activer la transcription hors ligne ?';

  @override
  String get voiceToolsModelNotice =>
      'Télécharger le modèle français de Vosk depuis alphacephei.com (43 Mo, environ 70 Mo une fois installé) ? Vos notes vocales restent sur cet appareil. Les transcriptions automatiques peuvent contenir des erreurs.';

  @override
  String get voiceToolsModelDownload => 'Télécharger';

  @override
  String get voiceToolsModelWorking => 'Téléchargement du modèle…';

  @override
  String get voiceToolsModelFailed =>
      'Téléchargement impossible. Vérifiez la connexion et l’espace disponible.';

  @override
  String get voiceNotePosition => 'Position dans la note vocale';

  @override
  String get chatLocationTitle => 'Position';

  @override
  String get chatLocationSharedTitle => 'Position partagée';

  @override
  String get chatLocationLatitude => 'Latitude';

  @override
  String get chatLocationLongitude => 'Longitude';

  @override
  String get chatLocationCopy => 'Copier';

  @override
  String get chatLocationCopied => 'Copié';

  @override
  String get chatLocationCopyCoordinates => 'Copier les coordonnées';

  @override
  String get chatLocationOpenInMaps => 'Ouvrir dans Maps';

  @override
  String get chatLocationOpenFailed =>
      'Aucune application de cartes n\'a pu s\'ouvrir';

  @override
  String get chatLocationMoreActions => 'Plus d\'actions';

  @override
  String get chatShareLocation => 'Envoyer ma position';

  @override
  String get chatShareLocationHint => 'Partager votre position actuelle';

  @override
  String get chatLocationLocating => 'Localisation en cours…';

  @override
  String get chatLocationConfirmTitle => 'Envoyer votre position ?';

  @override
  String chatLocationConfirmBody(int meters) {
    return 'Votre position actuelle (précision ±$meters m) sera partagée dans cette conversation.';
  }

  @override
  String get chatLocationSend => 'Envoyer';

  @override
  String get chatLocationPermissionDenied =>
      'Autorisez l\'accès à la position pour la partager.';

  @override
  String get chatLocationPermissionDeniedForever =>
      'L\'accès à la position est bloqué. Activez-le dans les réglages.';

  @override
  String get chatLocationServiceDisabled =>
      'La localisation est désactivée. Activez-la pour partager votre position.';

  @override
  String get chatLocationUnavailable =>
      'Impossible d\'obtenir votre position. Réessayez.';

  @override
  String get chatLocationPreview => '📍 Position';

  @override
  String get chatLocationOpenSettings => 'Réglages';

  @override
  String get contactsSearchHint => 'Nom, téléphone ou boutique';

  @override
  String get contactsFilterAll => 'Tous';

  @override
  String get contactsFilterDrivers => 'Livreurs';

  @override
  String get contactsFilterVendors => 'Partenaires';

  @override
  String get contactsFilterClients => 'Clients';

  @override
  String get contactsKindDriver => 'Livreur';

  @override
  String get contactsKindVendor => 'Partenaire';

  @override
  String get contactsKindClient => 'Client';

  @override
  String get contactsKindWattisend => 'Wattisend';

  @override
  String get contactsNoResultTitle => 'Aucun contact trouvé';

  @override
  String get contactsNoResultMessage =>
      'Essayez un nom, un numéro ou une boutique.';

  @override
  String get contactsUnavailableTitle => 'Liste indisponible';

  @override
  String get contactsUnavailableMessage =>
      'Cette liste n\'a pas pu être chargée. Tirez vers le bas pour réessayer.';

  @override
  String contactsPartialNotice(String sources) {
    return 'Indisponible pour le moment : $sources';
  }

  @override
  String get contactsNoAccount => 'Ce contact n\'a pas de compte joignable.';

  @override
  String get chatForwardSelect => 'Sélectionner';

  @override
  String get chatForward => 'Transférer';

  @override
  String chatForwardCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count messages sélectionnés',
      one: '1 message sélectionné',
    );
    return '$_temp0';
  }

  @override
  String chatForwardToMany(int count) {
    return 'Transférer à $count destinataires';
  }

  @override
  String chatForwardPartial(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Envoi incomplet pour $count destinataires.',
      one: 'Envoi incomplet pour 1 destinataire.',
    );
    return '$_temp0';
  }

  @override
  String get chatForwardTitle => 'Transférer vers…';

  @override
  String get chatForwardSearch => 'Nom, téléphone ou commande';

  @override
  String get chatForwardEmpty => 'Aucun destinataire trouvé';

  @override
  String chatForwardStarted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Transfert en cours vers $count destinataires…',
      one: 'Transfert en cours…',
    );
    return '$_temp0';
  }

  @override
  String get chatForwardIncomplete =>
      'Des messages transférés ne sont pas partis. Ouvrez la conversation pour réessayer.';

  @override
  String get chatForwardLost =>
      'Le transfert n’a pas pu se faire. Vérifiez la connexion, puis transférez à nouveau.';

  @override
  String get chatForwardFailed =>
      'Le transfert s’est interrompu. Réessayez pour envoyer les messages restants.';

  @override
  String get chatPhotoPreview => 'Aperçu photo';

  @override
  String get chatPhotoEdit => 'Modifier la photo';

  @override
  String get chatPhotoApply => 'Appliquer les modifications';

  @override
  String get chatPhotoUndo => 'Annuler la dernière modification';

  @override
  String get chatPhotoSend => 'Envoyer';

  @override
  String chatPhotoSelect(int number, int total) {
    return 'Photo $number sur $total';
  }

  @override
  String get chatPhotoOpenFailed => 'Impossible d’ouvrir cette photo.';

  @override
  String get chatPhotoSaveFailed =>
      'Impossible de préparer la photo retouchée. Réessayez.';

  @override
  String get chatPhotoSendFailed =>
      'Impossible d’envoyer les photos. Réessayez.';

  @override
  String get chatPhotoTooMany => 'Sélectionnez jusqu’à 10 photos.';

  @override
  String get chatPhotoPen => 'Dessin libre';

  @override
  String get chatPhotoLine => 'Ligne';

  @override
  String get chatPhotoRectangle => 'Rectangle';

  @override
  String get chatPhotoOval => 'Ovale';

  @override
  String get chatPhotoText => 'Texte';

  @override
  String get chatPhotoTextHint => 'Saisir du texte';

  @override
  String get chatPhotoPlaceText => 'Placer le texte';

  @override
  String get chatPhotoMoveText => 'Déplacer le texte';

  @override
  String get chatPhotoResizeText => 'Redimensionner le texte';

  @override
  String get chatPhotoThinStroke => 'Trait fin';

  @override
  String get chatPhotoMediumStroke => 'Trait moyen';

  @override
  String get chatPhotoThickStroke => 'Trait épais';

  @override
  String get chatPhotoWhite => 'Blanc';

  @override
  String get chatPhotoBlack => 'Noir';

  @override
  String get chatPhotoRed => 'Rouge';

  @override
  String get chatPhotoYellow => 'Jaune';

  @override
  String get chatPhotoGreen => 'Vert';

  @override
  String get chatPhotoBlue => 'Bleu';

  @override
  String get reactionsNoRecent => 'Aucun emoji récent';

  @override
  String get reactionsSearch => 'Rechercher un emoji';

  @override
  String get mediaTitle => 'Tous les médias';

  @override
  String get mediaRecent => 'Récents';

  @override
  String get mediaLastWeek => 'La semaine dernière';

  @override
  String get mediaThisMonth => 'Ce mois-ci';

  @override
  String get mediaFilterAll => 'Médias';

  @override
  String get mediaFilterDocs => 'Docs';

  @override
  String get mediaEmpty => 'Rien n’a encore été partagé dans cette discussion.';

  @override
  String get mediaLoadOlder => 'Charger les plus anciens';

  @override
  String get contactInfoTitle => 'Infos du contact';

  @override
  String get contactCall => 'Appel';

  @override
  String get chatPhotoDeleteText => 'Supprimer le texte';

  @override
  String get avatarCardMessage => 'Envoyer un message';

  @override
  String get chatTypingLabel => 'En train d’écrire…';

  @override
  String get settingsNotifications => 'Notifications';

  @override
  String get settingsHelpCenter => 'Centre d’aide';

  @override
  String get settingsReportProblem => 'Signaler un problème';

  @override
  String get settingsTerms => 'Conditions d’utilisation';

  @override
  String get settingsPrivacy => 'Politique de confidentialité';

  @override
  String get linkOpenFailed => 'Impossible d’ouvrir ce lien sur cet appareil.';

  @override
  String get forgotPasswordHelp =>
      'Pour réinitialiser votre mot de passe, adressez-vous à l’administrateur de votre équipe.';
}
