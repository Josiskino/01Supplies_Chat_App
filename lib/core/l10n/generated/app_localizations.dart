import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_fr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('fr'),
  ];

  /// Nom de l'application affiché dans les titres
  ///
  /// In fr, this message translates to:
  /// **'01 Chat'**
  String get appTitle;

  /// No description provided for @appTagline.
  ///
  /// In fr, this message translates to:
  /// **'Messagerie interne logistique'**
  String get appTagline;

  /// Onglet listant les fils de discussion
  ///
  /// In fr, this message translates to:
  /// **'Messages'**
  String get navConversations;

  /// Onglet listant l’historique des appels
  ///
  /// In fr, this message translates to:
  /// **'Appels'**
  String get navCalls;

  /// Onglet de l'annuaire des clients
  ///
  /// In fr, this message translates to:
  /// **'Contacts'**
  String get navContacts;

  /// Onglet du compte et des réglages
  ///
  /// In fr, this message translates to:
  /// **'Réglages'**
  String get navSettings;

  /// No description provided for @conversationsTitle.
  ///
  /// In fr, this message translates to:
  /// **'Conversations'**
  String get conversationsTitle;

  /// No description provided for @conversationsEmptyTitle.
  ///
  /// In fr, this message translates to:
  /// **'Aucune conversation'**
  String get conversationsEmptyTitle;

  /// No description provided for @conversationsEmptyMessage.
  ///
  /// In fr, this message translates to:
  /// **'Les demandes des clients apparaîtront ici.'**
  String get conversationsEmptyMessage;

  /// No description provided for @callsTitle.
  ///
  /// In fr, this message translates to:
  /// **'Appels'**
  String get callsTitle;

  /// No description provided for @callsEmptyTitle.
  ///
  /// In fr, this message translates to:
  /// **'Aucun appel'**
  String get callsEmptyTitle;

  /// No description provided for @callsEmptyMessage.
  ///
  /// In fr, this message translates to:
  /// **'L\'historique de vos appels s\'affichera ici.'**
  String get callsEmptyMessage;

  /// No description provided for @contactsTitle.
  ///
  /// In fr, this message translates to:
  /// **'Contacts'**
  String get contactsTitle;

  /// No description provided for @contactsEmptyTitle.
  ///
  /// In fr, this message translates to:
  /// **'Aucun contact'**
  String get contactsEmptyTitle;

  /// No description provided for @contactsEmptyMessage.
  ///
  /// In fr, this message translates to:
  /// **'Livreurs, vendeurs et clients s\'afficheront ici.'**
  String get contactsEmptyMessage;

  /// No description provided for @accountTitle.
  ///
  /// In fr, this message translates to:
  /// **'Réglages'**
  String get accountTitle;

  /// No description provided for @settingsTitle.
  ///
  /// In fr, this message translates to:
  /// **'Réglages'**
  String get settingsTitle;

  /// No description provided for @themeLabel.
  ///
  /// In fr, this message translates to:
  /// **'Thème'**
  String get themeLabel;

  /// No description provided for @themeSystem.
  ///
  /// In fr, this message translates to:
  /// **'Système'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In fr, this message translates to:
  /// **'Clair'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In fr, this message translates to:
  /// **'Sombre'**
  String get themeDark;

  /// No description provided for @languageLabel.
  ///
  /// In fr, this message translates to:
  /// **'Langue'**
  String get languageLabel;

  /// No description provided for @languageFrench.
  ///
  /// In fr, this message translates to:
  /// **'Français'**
  String get languageFrench;

  /// No description provided for @languageEnglish.
  ///
  /// In fr, this message translates to:
  /// **'Anglais'**
  String get languageEnglish;

  /// No description provided for @signIn.
  ///
  /// In fr, this message translates to:
  /// **'Se connecter'**
  String get signIn;

  /// No description provided for @signOut.
  ///
  /// In fr, this message translates to:
  /// **'Se déconnecter'**
  String get signOut;

  /// No description provided for @emailLabel.
  ///
  /// In fr, this message translates to:
  /// **'Adresse e-mail'**
  String get emailLabel;

  /// No description provided for @passwordLabel.
  ///
  /// In fr, this message translates to:
  /// **'Mot de passe'**
  String get passwordLabel;

  /// No description provided for @loginTitle.
  ///
  /// In fr, this message translates to:
  /// **'Connexion'**
  String get loginTitle;

  /// No description provided for @loginSubtitle.
  ///
  /// In fr, this message translates to:
  /// **'Espace réservé à l\'équipe logistique 01Supplies'**
  String get loginSubtitle;

  /// No description provided for @forgotPassword.
  ///
  /// In fr, this message translates to:
  /// **'Mot de passe oublié ?'**
  String get forgotPassword;

  /// No description provided for @retry.
  ///
  /// In fr, this message translates to:
  /// **'Réessayer'**
  String get retry;

  /// No description provided for @cancel.
  ///
  /// In fr, this message translates to:
  /// **'Annuler'**
  String get cancel;

  /// No description provided for @confirm.
  ///
  /// In fr, this message translates to:
  /// **'Confirmer'**
  String get confirm;

  /// No description provided for @search.
  ///
  /// In fr, this message translates to:
  /// **'Rechercher'**
  String get search;

  /// No description provided for @loading.
  ///
  /// In fr, this message translates to:
  /// **'Chargement…'**
  String get loading;

  /// No description provided for @errorGeneric.
  ///
  /// In fr, this message translates to:
  /// **'Une erreur est survenue.'**
  String get errorGeneric;

  /// No description provided for @errorNetwork.
  ///
  /// In fr, this message translates to:
  /// **'Connexion impossible. Vérifiez votre réseau et réessayez.'**
  String get errorNetwork;

  /// Erreur affichée quand un tirer-pour-actualiser échoue
  ///
  /// In fr, this message translates to:
  /// **'Actualisation impossible. Réessayez.'**
  String get refreshFailed;

  /// Nombre de messages non lus
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =0{Aucun message non lu} =1{1 message non lu} other{{count} messages non lus}}'**
  String unreadCount(int count);

  /// No description provided for @callsEmptyMessageAgent.
  ///
  /// In fr, this message translates to:
  /// **'Les appels reçus et vos rappels apparaîtront ici.'**
  String get callsEmptyMessageAgent;

  /// No description provided for @callsMissedEmptyTitle.
  ///
  /// In fr, this message translates to:
  /// **'Aucun appel manqué'**
  String get callsMissedEmptyTitle;

  /// No description provided for @callsUnavailableTitle.
  ///
  /// In fr, this message translates to:
  /// **'Appels indisponibles'**
  String get callsUnavailableTitle;

  /// No description provided for @callsUnavailableMessage.
  ///
  /// In fr, this message translates to:
  /// **'Les appels au support ne sont pas activés.'**
  String get callsUnavailableMessage;

  /// No description provided for @callsFilterAll.
  ///
  /// In fr, this message translates to:
  /// **'Tous'**
  String get callsFilterAll;

  /// No description provided for @callsFilterMissed.
  ///
  /// In fr, this message translates to:
  /// **'Manqués'**
  String get callsFilterMissed;

  /// No description provided for @callsMicrophoneRequired.
  ///
  /// In fr, this message translates to:
  /// **'Autorisez le microphone pour passer et recevoir des appels.'**
  String get callsMicrophoneRequired;

  /// No description provided for @callsAllowMicrophone.
  ///
  /// In fr, this message translates to:
  /// **'Autoriser le microphone'**
  String get callsAllowMicrophone;

  /// No description provided for @callsMicrophoneDialogTitle.
  ///
  /// In fr, this message translates to:
  /// **'Accès au microphone'**
  String get callsMicrophoneDialogTitle;

  /// No description provided for @callsMicrophoneDialogMessage.
  ///
  /// In fr, this message translates to:
  /// **'01 Chat utilise le microphone uniquement pendant les appels. Autorisez l’accès pour répondre et rappeler.'**
  String get callsMicrophoneDialogMessage;

  /// No description provided for @callsMicrophoneDialogContinue.
  ///
  /// In fr, this message translates to:
  /// **'Continuer'**
  String get callsMicrophoneDialogContinue;

  /// No description provided for @availabilityLabel.
  ///
  /// In fr, this message translates to:
  /// **'Statut d\'appel'**
  String get availabilityLabel;

  /// No description provided for @availabilityAvailable.
  ///
  /// In fr, this message translates to:
  /// **'Disponible'**
  String get availabilityAvailable;

  /// No description provided for @availabilityPaused.
  ///
  /// In fr, this message translates to:
  /// **'En pause'**
  String get availabilityPaused;

  /// No description provided for @availabilityBusy.
  ///
  /// In fr, this message translates to:
  /// **'En appel'**
  String get availabilityBusy;

  /// No description provided for @availabilityOffline.
  ///
  /// In fr, this message translates to:
  /// **'Hors ligne'**
  String get availabilityOffline;

  /// No description provided for @availabilityAvailableHint.
  ///
  /// In fr, this message translates to:
  /// **'Vous recevez les appels des clients.'**
  String get availabilityAvailableHint;

  /// No description provided for @availabilityPausedHint.
  ///
  /// In fr, this message translates to:
  /// **'Vous ne recevez plus d\'appels.'**
  String get availabilityPausedHint;

  /// No description provided for @availabilityBusyHint.
  ///
  /// In fr, this message translates to:
  /// **'Les nouveaux appels vont à vos collègues.'**
  String get availabilityBusyHint;

  /// No description provided for @availabilityOfflineHint.
  ///
  /// In fr, this message translates to:
  /// **'Service d\'appels non joignable.'**
  String get availabilityOfflineHint;

  /// No description provided for @incomingCallsTitle.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{Appel entrant} other{{count} appels entrants}}'**
  String incomingCallsTitle(int count);

  /// No description provided for @incomingCallAccept.
  ///
  /// In fr, this message translates to:
  /// **'Répondre'**
  String get incomingCallAccept;

  /// No description provided for @incomingCallDecline.
  ///
  /// In fr, this message translates to:
  /// **'Refuser'**
  String get incomingCallDecline;

  /// No description provided for @incomingCallWaiting.
  ///
  /// In fr, this message translates to:
  /// **'Attend depuis {duration}'**
  String incomingCallWaiting(String duration);

  /// No description provided for @callsWaitingQueue.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{1 appel en attente} other{{count} appels en attente}}'**
  String callsWaitingQueue(int count);

  /// No description provided for @callDurationSeconds.
  ///
  /// In fr, this message translates to:
  /// **'{seconds} s'**
  String callDurationSeconds(int seconds);

  /// No description provided for @callDurationMinutes.
  ///
  /// In fr, this message translates to:
  /// **'{minutes} min {seconds} s'**
  String callDurationMinutes(int minutes, int seconds);

  /// No description provided for @callRoleClient.
  ///
  /// In fr, this message translates to:
  /// **'Client'**
  String get callRoleClient;

  /// No description provided for @callRoleDriver.
  ///
  /// In fr, this message translates to:
  /// **'Livreur'**
  String get callRoleDriver;

  /// No description provided for @callRoleVendor.
  ///
  /// In fr, this message translates to:
  /// **'Vendeur'**
  String get callRoleVendor;

  /// No description provided for @callStatusRinging.
  ///
  /// In fr, this message translates to:
  /// **'Sonnerie…'**
  String get callStatusRinging;

  /// No description provided for @callStatusIncomingRinging.
  ///
  /// In fr, this message translates to:
  /// **'Entrant · sonnerie'**
  String get callStatusIncomingRinging;

  /// No description provided for @callStatusInProgress.
  ///
  /// In fr, this message translates to:
  /// **'En cours'**
  String get callStatusInProgress;

  /// No description provided for @callStatusIncomingInProgress.
  ///
  /// In fr, this message translates to:
  /// **'Entrant · en cours'**
  String get callStatusIncomingInProgress;

  /// No description provided for @callStatusDeclined.
  ///
  /// In fr, this message translates to:
  /// **'Refusé'**
  String get callStatusDeclined;

  /// No description provided for @callStatusCancelled.
  ///
  /// In fr, this message translates to:
  /// **'Annulé'**
  String get callStatusCancelled;

  /// No description provided for @callStatusNoAnswer.
  ///
  /// In fr, this message translates to:
  /// **'Sans réponse'**
  String get callStatusNoAnswer;

  /// No description provided for @callStatusMissed.
  ///
  /// In fr, this message translates to:
  /// **'Manqué'**
  String get callStatusMissed;

  /// No description provided for @callStatusAnswered.
  ///
  /// In fr, this message translates to:
  /// **'Répondu'**
  String get callStatusAnswered;

  /// No description provided for @callStatusUnavailable.
  ///
  /// In fr, this message translates to:
  /// **'Support indisponible'**
  String get callStatusUnavailable;

  /// No description provided for @callStatusEnded.
  ///
  /// In fr, this message translates to:
  /// **'Terminé'**
  String get callStatusEnded;

  /// No description provided for @callStatusIncomingEnded.
  ///
  /// In fr, this message translates to:
  /// **'Entrant · terminé'**
  String get callStatusIncomingEnded;

  /// No description provided for @callOutgoing.
  ///
  /// In fr, this message translates to:
  /// **'Sortant · {status}'**
  String callOutgoing(String status);

  /// No description provided for @callAnsweredBy.
  ///
  /// In fr, this message translates to:
  /// **'Répondu par {name}'**
  String callAnsweredBy(String name);

  /// No description provided for @callStartedBy.
  ///
  /// In fr, this message translates to:
  /// **'Lancé par {name}'**
  String callStartedBy(String name);

  /// No description provided for @callEndReasonEndedByYou.
  ///
  /// In fr, this message translates to:
  /// **'Vous avez raccroché'**
  String get callEndReasonEndedByYou;

  /// No description provided for @callEndReasonEndedByPeer.
  ///
  /// In fr, this message translates to:
  /// **'Raccroché par l\'interlocuteur'**
  String get callEndReasonEndedByPeer;

  /// No description provided for @callEndReasonPeerLeft.
  ///
  /// In fr, this message translates to:
  /// **'Interlocuteur déconnecté'**
  String get callEndReasonPeerLeft;

  /// No description provided for @callEndReasonAudioFailed.
  ///
  /// In fr, this message translates to:
  /// **'Échec de la connexion audio'**
  String get callEndReasonAudioFailed;

  /// No description provided for @callEndReasonNetwork.
  ///
  /// In fr, this message translates to:
  /// **'Coupure réseau'**
  String get callEndReasonNetwork;

  /// No description provided for @callEndReasonTimeout.
  ///
  /// In fr, this message translates to:
  /// **'Personne n\'a répondu à temps'**
  String get callEndReasonTimeout;

  /// No description provided for @callEndReasonNoAgent.
  ///
  /// In fr, this message translates to:
  /// **'Aucun agent disponible'**
  String get callEndReasonNoAgent;

  /// No description provided for @callEndReasonDeclined.
  ///
  /// In fr, this message translates to:
  /// **'Refusé'**
  String get callEndReasonDeclined;

  /// No description provided for @callEndReasonCancelled.
  ///
  /// In fr, this message translates to:
  /// **'Raccroché par l\'appelant'**
  String get callEndReasonCancelled;

  /// No description provided for @callEndReasonServerRestart.
  ///
  /// In fr, this message translates to:
  /// **'Redémarrage du service'**
  String get callEndReasonServerRestart;

  /// No description provided for @callEndReasonOtherDevice.
  ///
  /// In fr, this message translates to:
  /// **'Pris sur un autre appareil'**
  String get callEndReasonOtherDevice;

  /// No description provided for @callEndReasonRevoked.
  ///
  /// In fr, this message translates to:
  /// **'Accès révoqué'**
  String get callEndReasonRevoked;

  /// No description provided for @callEndReasonMicrophone.
  ///
  /// In fr, this message translates to:
  /// **'Microphone indisponible'**
  String get callEndReasonMicrophone;

  /// Call history: short status of an answered incoming call
  ///
  /// In fr, this message translates to:
  /// **'Entrant'**
  String get callDirectionIncoming;

  /// Call history: short status of an answered outgoing callback
  ///
  /// In fr, this message translates to:
  /// **'Sortant'**
  String get callDirectionOutgoing;

  /// Call history: time column for a call made yesterday
  ///
  /// In fr, this message translates to:
  /// **'Hier'**
  String get callsYesterday;

  /// Call history: the signed-in agent, shown instead of their own name
  ///
  /// In fr, this message translates to:
  /// **'Vous'**
  String get callsByYou;

  /// No description provided for @callCallback.
  ///
  /// In fr, this message translates to:
  /// **'Rappeler'**
  String get callCallback;

  /// No description provided for @callCallbackTooltip.
  ///
  /// In fr, this message translates to:
  /// **'Appeler'**
  String get callCallbackTooltip;

  /// No description provided for @callOpenConversation.
  ///
  /// In fr, this message translates to:
  /// **'Ouvrir la conversation'**
  String get callOpenConversation;

  /// No description provided for @callMinimize.
  ///
  /// In fr, this message translates to:
  /// **'Réduire'**
  String get callMinimize;

  /// No description provided for @callNoActive.
  ///
  /// In fr, this message translates to:
  /// **'Aucun appel en cours'**
  String get callNoActive;

  /// No description provided for @callPlacing.
  ///
  /// In fr, this message translates to:
  /// **'Appel en cours…'**
  String get callPlacing;

  /// No description provided for @callIncomingAudio.
  ///
  /// In fr, this message translates to:
  /// **'Appel audio entrant'**
  String get callIncomingAudio;

  /// No description provided for @callConnecting.
  ///
  /// In fr, this message translates to:
  /// **'Connexion audio…'**
  String get callConnecting;

  /// No description provided for @callMute.
  ///
  /// In fr, this message translates to:
  /// **'Couper le micro'**
  String get callMute;

  /// No description provided for @callUnmute.
  ///
  /// In fr, this message translates to:
  /// **'Activer le micro'**
  String get callUnmute;

  /// No description provided for @callSpeaker.
  ///
  /// In fr, this message translates to:
  /// **'Haut-parleur'**
  String get callSpeaker;

  /// No description provided for @callEarpiece.
  ///
  /// In fr, this message translates to:
  /// **'Écouteur'**
  String get callEarpiece;

  /// No description provided for @callAudioBluetooth.
  ///
  /// In fr, this message translates to:
  /// **'Bluetooth'**
  String get callAudioBluetooth;

  /// No description provided for @callAudioHeadset.
  ///
  /// In fr, this message translates to:
  /// **'Casque'**
  String get callAudioHeadset;

  /// No description provided for @callPeerMuted.
  ///
  /// In fr, this message translates to:
  /// **'Son micro est coupé'**
  String get callPeerMuted;

  /// No description provided for @callHangUp.
  ///
  /// In fr, this message translates to:
  /// **'Raccrocher'**
  String get callHangUp;

  /// No description provided for @callHealthLocalPoor.
  ///
  /// In fr, this message translates to:
  /// **'Votre connexion est instable'**
  String get callHealthLocalPoor;

  /// No description provided for @callHealthRemotePoor.
  ///
  /// In fr, this message translates to:
  /// **'La connexion de votre interlocuteur est instable'**
  String get callHealthRemotePoor;

  /// No description provided for @callHealthReconnecting.
  ///
  /// In fr, this message translates to:
  /// **'Reconnexion audio…'**
  String get callHealthReconnecting;

  /// No description provided for @callSupportBrand.
  ///
  /// In fr, this message translates to:
  /// **'Support 01Supplies'**
  String get callSupportBrand;

  /// No description provided for @callOpen.
  ///
  /// In fr, this message translates to:
  /// **'Ouvrir l\'appel'**
  String get callOpen;

  /// No description provided for @callErrorUnauthorized.
  ///
  /// In fr, this message translates to:
  /// **'Session d\'appel expirée. Reconnectez-vous.'**
  String get callErrorUnauthorized;

  /// No description provided for @callErrorForbidden.
  ///
  /// In fr, this message translates to:
  /// **'Action non autorisée sur cet appel.'**
  String get callErrorForbidden;

  /// No description provided for @callErrorUnavailable.
  ///
  /// In fr, this message translates to:
  /// **'Service d\'appels indisponible pour le moment.'**
  String get callErrorUnavailable;

  /// No description provided for @callErrorBusy.
  ///
  /// In fr, this message translates to:
  /// **'Vous êtes déjà en appel.'**
  String get callErrorBusy;

  /// No description provided for @callErrorAlreadyTaken.
  ///
  /// In fr, this message translates to:
  /// **'Un collègue a déjà pris cet appel.'**
  String get callErrorAlreadyTaken;

  /// No description provided for @callErrorNotFound.
  ///
  /// In fr, this message translates to:
  /// **'Cet appel n\'existe plus.'**
  String get callErrorNotFound;

  /// No description provided for @callErrorNotAccepted.
  ///
  /// In fr, this message translates to:
  /// **'L\'appel n\'a pas encore été accepté.'**
  String get callErrorNotAccepted;

  /// No description provided for @callErrorNetwork.
  ///
  /// In fr, this message translates to:
  /// **'Connexion au service d\'appels impossible. Vérifiez votre réseau.'**
  String get callErrorNetwork;

  /// No description provided for @callErrorAudio.
  ///
  /// In fr, this message translates to:
  /// **'La connexion audio a échoué.'**
  String get callErrorAudio;

  /// No description provided for @callErrorDisabled.
  ///
  /// In fr, this message translates to:
  /// **'Les appels sont temporairement désactivés.'**
  String get callErrorDisabled;

  /// No description provided for @callErrorRateLimited.
  ///
  /// In fr, this message translates to:
  /// **'Trop de tentatives. Patientez quelques secondes.'**
  String get callErrorRateLimited;

  /// No description provided for @callErrorOtherDevice.
  ///
  /// In fr, this message translates to:
  /// **'Appel pris sur un autre appareil'**
  String get callErrorOtherDevice;

  /// No description provided for @callErrorGeneric.
  ///
  /// In fr, this message translates to:
  /// **'L\'appel a échoué.'**
  String get callErrorGeneric;

  /// No description provided for @callNotificationTitle.
  ///
  /// In fr, this message translates to:
  /// **'Appel entrant · {name}'**
  String callNotificationTitle(String name);

  /// No description provided for @callRingtoneMute.
  ///
  /// In fr, this message translates to:
  /// **'Couper la sonnerie'**
  String get callRingtoneMute;

  /// No description provided for @callRingtoneUnmute.
  ///
  /// In fr, this message translates to:
  /// **'Activer la sonnerie'**
  String get callRingtoneUnmute;

  /// Order reference shown in parentheses after the contact name
  ///
  /// In fr, this message translates to:
  /// **'({number})'**
  String inboxOrderNumber(String number);

  /// Support request nobody has claimed yet
  ///
  /// In fr, this message translates to:
  /// **'Non assignée'**
  String get inboxTicketUnclaimed;

  /// Support request assigned to the signed-in agent
  ///
  /// In fr, this message translates to:
  /// **'Vous'**
  String get inboxTicketMine;

  /// Support request assigned to an agent whose name is unknown
  ///
  /// In fr, this message translates to:
  /// **'Assignée'**
  String get inboxTicketAssigned;

  /// Accessibility label of a support request assigned to another agent
  ///
  /// In fr, this message translates to:
  /// **'Assignée à {name}'**
  String inboxTicketAssignedTo(String name);

  /// Empty conversation list
  ///
  /// In fr, this message translates to:
  /// **'Aucune conversation'**
  String get inboxEmpty;

  /// No description provided for @inboxSupportTab.
  ///
  /// In fr, this message translates to:
  /// **'Support'**
  String get inboxSupportTab;

  /// No description provided for @inboxDirectTab.
  ///
  /// In fr, this message translates to:
  /// **'Direct'**
  String get inboxDirectTab;

  /// No description provided for @inboxUnreadMessages.
  ///
  /// In fr, this message translates to:
  /// **'Messages non lus'**
  String get inboxUnreadMessages;

  /// Search field hint of the conversation list
  ///
  /// In fr, this message translates to:
  /// **'Rechercher une conversation'**
  String get inboxSearchHint;

  /// Avatar role indicator: customer
  ///
  /// In fr, this message translates to:
  /// **'Client'**
  String get inboxRoleClient;

  /// Avatar role indicator: delivery driver
  ///
  /// In fr, this message translates to:
  /// **'Livreur'**
  String get inboxRoleDelivery;

  /// Avatar role indicator: vendor
  ///
  /// In fr, this message translates to:
  /// **'Vendeur'**
  String get inboxRoleVendor;

  /// No description provided for @chatAttachDocument.
  ///
  /// In fr, this message translates to:
  /// **'Document'**
  String get chatAttachDocument;

  /// No description provided for @chatAttachVideo.
  ///
  /// In fr, this message translates to:
  /// **'Vidéo'**
  String get chatAttachVideo;

  /// No description provided for @chatVideoOpenAction.
  ///
  /// In fr, this message translates to:
  /// **'Lire la vidéo'**
  String get chatVideoOpenAction;

  /// No description provided for @chatVideoUnsupported.
  ///
  /// In fr, this message translates to:
  /// **'Choisissez une vidéo MP4, MOV, MPEG, AVI, WebM ou MKV.'**
  String get chatVideoUnsupported;

  /// No description provided for @chatLinkOpenFailed.
  ///
  /// In fr, this message translates to:
  /// **'Impossible d’ouvrir ce lien.'**
  String get chatLinkOpenFailed;

  /// No description provided for @chatAttachChooseImages.
  ///
  /// In fr, this message translates to:
  /// **'Choisir des images'**
  String get chatAttachChooseImages;

  /// No description provided for @chatAttachChooseDocument.
  ///
  /// In fr, this message translates to:
  /// **'Choisir un document'**
  String get chatAttachChooseDocument;

  /// No description provided for @chatDocumentTypeGroup.
  ///
  /// In fr, this message translates to:
  /// **'Documents'**
  String get chatDocumentTypeGroup;

  /// No description provided for @chatDocumentSave.
  ///
  /// In fr, this message translates to:
  /// **'Enregistrer une copie…'**
  String get chatDocumentSave;

  /// No description provided for @chatDocumentOpenAction.
  ///
  /// In fr, this message translates to:
  /// **'Ouvrir le document'**
  String get chatDocumentOpenAction;

  /// No description provided for @chatDocumentDownloading.
  ///
  /// In fr, this message translates to:
  /// **'Téléchargement… {percent} %'**
  String chatDocumentDownloading(int percent);

  /// No description provided for @chatDocumentUploading.
  ///
  /// In fr, this message translates to:
  /// **'Envoi… {percent} %'**
  String chatDocumentUploading(int percent);

  /// No description provided for @chatDocumentUnavailable.
  ///
  /// In fr, this message translates to:
  /// **'Fichier indisponible'**
  String get chatDocumentUnavailable;

  /// No description provided for @chatDocumentRetry.
  ///
  /// In fr, this message translates to:
  /// **'Réessayer'**
  String get chatDocumentRetry;

  /// No description provided for @chatDocumentDownloadFailed.
  ///
  /// In fr, this message translates to:
  /// **'Téléchargement impossible. Vérifiez votre connexion et réessayez.'**
  String get chatDocumentDownloadFailed;

  /// No description provided for @chatDocumentExpired.
  ///
  /// In fr, this message translates to:
  /// **'Le lien du fichier a expiré. Réessayez.'**
  String get chatDocumentExpired;

  /// No description provided for @chatDocumentNoViewer.
  ///
  /// In fr, this message translates to:
  /// **'Aucune application ne peut ouvrir ce fichier.'**
  String get chatDocumentNoViewer;

  /// No description provided for @chatDocumentStorageFailed.
  ///
  /// In fr, this message translates to:
  /// **'Impossible d’enregistrer le fichier sur cet appareil.'**
  String get chatDocumentStorageFailed;

  /// No description provided for @chatDocumentSaved.
  ///
  /// In fr, this message translates to:
  /// **'Copie enregistrée.'**
  String get chatDocumentSaved;

  /// No description provided for @profilePhotoViewLabel.
  ///
  /// In fr, this message translates to:
  /// **'Voir la photo de profil de {name}'**
  String profilePhotoViewLabel(String name);

  /// No description provided for @profilePhotoUnavailable.
  ///
  /// In fr, this message translates to:
  /// **'Photo indisponible'**
  String get profilePhotoUnavailable;

  /// No description provided for @profilePhotoRoleDriver.
  ///
  /// In fr, this message translates to:
  /// **'Livreur'**
  String get profilePhotoRoleDriver;

  /// No description provided for @profilePhotoRoleClient.
  ///
  /// In fr, this message translates to:
  /// **'Client'**
  String get profilePhotoRoleClient;

  /// No description provided for @profilePhotoRoleSupport.
  ///
  /// In fr, this message translates to:
  /// **'Support'**
  String get profilePhotoRoleSupport;

  /// No description provided for @profilePhotoRoleVendor.
  ///
  /// In fr, this message translates to:
  /// **'Vendeur'**
  String get profilePhotoRoleVendor;

  /// No description provided for @chatDocumentTooLarge.
  ///
  /// In fr, this message translates to:
  /// **'Ce fichier dépasse {max} Mo, la taille maximale autorisée.'**
  String chatDocumentTooLarge(int max);

  /// No description provided for @chatDocumentEmpty.
  ///
  /// In fr, this message translates to:
  /// **'Ce fichier est vide.'**
  String get chatDocumentEmpty;

  /// No description provided for @chatDocumentUnsupported.
  ///
  /// In fr, this message translates to:
  /// **'Format non pris en charge. Formats acceptés : PDF, Word, Excel, PowerPoint, TXT et CSV.'**
  String get chatDocumentUnsupported;

  /// No description provided for @chatDocumentSendFailed.
  ///
  /// In fr, this message translates to:
  /// **'Envoi du document impossible. Réessayez.'**
  String get chatDocumentSendFailed;

  /// No description provided for @chatDocumentPickFailed.
  ///
  /// In fr, this message translates to:
  /// **'Impossible d’accéder aux fichiers.'**
  String get chatDocumentPickFailed;

  /// No description provided for @chatFileSizeBytes.
  ///
  /// In fr, this message translates to:
  /// **'o'**
  String get chatFileSizeBytes;

  /// No description provided for @chatFileSizeKb.
  ///
  /// In fr, this message translates to:
  /// **'Ko'**
  String get chatFileSizeKb;

  /// No description provided for @chatFileSizeMb.
  ///
  /// In fr, this message translates to:
  /// **'Mo'**
  String get chatFileSizeMb;

  /// Accessibility label of the voice note waveform slider
  ///
  /// In fr, this message translates to:
  /// **'Position dans la note vocale'**
  String get voiceNotePosition;

  /// Chat location sharing
  ///
  /// In fr, this message translates to:
  /// **'Position'**
  String get chatLocationTitle;

  /// Chat location sharing
  ///
  /// In fr, this message translates to:
  /// **'Position partagée'**
  String get chatLocationSharedTitle;

  /// Chat location sharing
  ///
  /// In fr, this message translates to:
  /// **'Latitude'**
  String get chatLocationLatitude;

  /// Chat location sharing
  ///
  /// In fr, this message translates to:
  /// **'Longitude'**
  String get chatLocationLongitude;

  /// Chat location sharing
  ///
  /// In fr, this message translates to:
  /// **'Copier'**
  String get chatLocationCopy;

  /// Chat location sharing
  ///
  /// In fr, this message translates to:
  /// **'Copié'**
  String get chatLocationCopied;

  /// Chat location sharing
  ///
  /// In fr, this message translates to:
  /// **'Copier les coordonnées'**
  String get chatLocationCopyCoordinates;

  /// Chat location sharing
  ///
  /// In fr, this message translates to:
  /// **'Ouvrir dans Maps'**
  String get chatLocationOpenInMaps;

  /// Chat location sharing
  ///
  /// In fr, this message translates to:
  /// **'Aucune application de cartes n\'a pu s\'ouvrir'**
  String get chatLocationOpenFailed;

  /// Chat location sharing
  ///
  /// In fr, this message translates to:
  /// **'Plus d\'actions'**
  String get chatLocationMoreActions;

  /// Chat location sharing
  ///
  /// In fr, this message translates to:
  /// **'Envoyer ma position'**
  String get chatShareLocation;

  /// Chat location sharing
  ///
  /// In fr, this message translates to:
  /// **'Partager votre position actuelle'**
  String get chatShareLocationHint;

  /// Chat location sharing
  ///
  /// In fr, this message translates to:
  /// **'Localisation en cours…'**
  String get chatLocationLocating;

  /// Chat location sharing
  ///
  /// In fr, this message translates to:
  /// **'Envoyer votre position ?'**
  String get chatLocationConfirmTitle;

  /// Chat location sharing
  ///
  /// In fr, this message translates to:
  /// **'Votre position actuelle (précision ±{meters} m) sera partagée dans cette conversation.'**
  String chatLocationConfirmBody(int meters);

  /// Chat location sharing
  ///
  /// In fr, this message translates to:
  /// **'Envoyer'**
  String get chatLocationSend;

  /// Chat location sharing
  ///
  /// In fr, this message translates to:
  /// **'Autorisez l\'accès à la position pour la partager.'**
  String get chatLocationPermissionDenied;

  /// Chat location sharing
  ///
  /// In fr, this message translates to:
  /// **'L\'accès à la position est bloqué. Activez-le dans les réglages.'**
  String get chatLocationPermissionDeniedForever;

  /// Chat location sharing
  ///
  /// In fr, this message translates to:
  /// **'La localisation est désactivée. Activez-la pour partager votre position.'**
  String get chatLocationServiceDisabled;

  /// Chat location sharing
  ///
  /// In fr, this message translates to:
  /// **'Impossible d\'obtenir votre position. Réessayez.'**
  String get chatLocationUnavailable;

  /// Chat location sharing
  ///
  /// In fr, this message translates to:
  /// **'📍 Position'**
  String get chatLocationPreview;

  /// Chat location sharing
  ///
  /// In fr, this message translates to:
  /// **'Réglages'**
  String get chatLocationOpenSettings;

  /// Contacts directory
  ///
  /// In fr, this message translates to:
  /// **'Nom, téléphone ou boutique'**
  String get contactsSearchHint;

  /// No description provided for @contactsFilterAll.
  ///
  /// In fr, this message translates to:
  /// **'Tous'**
  String get contactsFilterAll;

  /// No description provided for @contactsFilterDrivers.
  ///
  /// In fr, this message translates to:
  /// **'Livreurs'**
  String get contactsFilterDrivers;

  /// No description provided for @contactsFilterVendors.
  ///
  /// In fr, this message translates to:
  /// **'Vendeurs'**
  String get contactsFilterVendors;

  /// No description provided for @contactsFilterClients.
  ///
  /// In fr, this message translates to:
  /// **'Clients'**
  String get contactsFilterClients;

  /// No description provided for @contactsKindDriver.
  ///
  /// In fr, this message translates to:
  /// **'Livreur'**
  String get contactsKindDriver;

  /// No description provided for @contactsKindVendor.
  ///
  /// In fr, this message translates to:
  /// **'Vendeur'**
  String get contactsKindVendor;

  /// No description provided for @contactsKindClient.
  ///
  /// In fr, this message translates to:
  /// **'Client'**
  String get contactsKindClient;

  /// No description provided for @contactsNoResultTitle.
  ///
  /// In fr, this message translates to:
  /// **'Aucun contact trouvé'**
  String get contactsNoResultTitle;

  /// No description provided for @contactsNoResultMessage.
  ///
  /// In fr, this message translates to:
  /// **'Essayez un nom, un numéro ou une boutique.'**
  String get contactsNoResultMessage;

  /// No description provided for @contactsUnavailableTitle.
  ///
  /// In fr, this message translates to:
  /// **'Liste indisponible'**
  String get contactsUnavailableTitle;

  /// No description provided for @contactsUnavailableMessage.
  ///
  /// In fr, this message translates to:
  /// **'Cette liste n\'a pas pu être chargée. Tirez vers le bas pour réessayer.'**
  String get contactsUnavailableMessage;

  /// Contacts directory sources that failed to load
  ///
  /// In fr, this message translates to:
  /// **'Indisponible pour le moment : {sources}'**
  String contactsPartialNotice(String sources);

  /// No description provided for @contactsNoAccount.
  ///
  /// In fr, this message translates to:
  /// **'Ce contact n\'a pas de compte joignable.'**
  String get contactsNoAccount;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'fr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'fr':
      return AppLocalizationsFr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
