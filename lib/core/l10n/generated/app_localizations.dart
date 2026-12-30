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

  /// No description provided for @waitingCustomers.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{Un client attend l’équipe} other{{count} clients attendent l’équipe}}'**
  String waitingCustomers(int count);

  /// No description provided for @waitingMinutes.
  ///
  /// In fr, this message translates to:
  /// **'{count} min'**
  String waitingMinutes(int count);

  /// No description provided for @waitingHours.
  ///
  /// In fr, this message translates to:
  /// **'{count} h'**
  String waitingHours(int count);

  /// No description provided for @waitingDays.
  ///
  /// In fr, this message translates to:
  /// **'{count} j'**
  String waitingDays(int count);

  /// No description provided for @waitingSemantics.
  ///
  /// In fr, this message translates to:
  /// **'Attend l’équipe depuis {wait}'**
  String waitingSemantics(String wait);

  /// No description provided for @waitingAnswer.
  ///
  /// In fr, this message translates to:
  /// **'Répondre'**
  String get waitingAnswer;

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

  /// Full order reference below the header of an open support thread
  ///
  /// In fr, this message translates to:
  /// **'Commande {number}'**
  String chatOrderNumber(String number);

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

  /// No description provided for @supportCaseTitle.
  ///
  /// In fr, this message translates to:
  /// **'Dossier support'**
  String get supportCaseTitle;

  /// No description provided for @supportCaseAssigned.
  ///
  /// In fr, this message translates to:
  /// **'Responsable'**
  String get supportCaseAssigned;

  /// No description provided for @supportCaseOpen.
  ///
  /// In fr, this message translates to:
  /// **'Ouvert'**
  String get supportCaseOpen;

  /// No description provided for @supportCaseInProgress.
  ///
  /// In fr, this message translates to:
  /// **'En cours'**
  String get supportCaseInProgress;

  /// No description provided for @supportCaseResolved.
  ///
  /// In fr, this message translates to:
  /// **'Résolu'**
  String get supportCaseResolved;

  /// No description provided for @supportCaseClosed.
  ///
  /// In fr, this message translates to:
  /// **'Clos'**
  String get supportCaseClosed;

  /// No description provided for @supportCaseStatus.
  ///
  /// In fr, this message translates to:
  /// **'Statut'**
  String get supportCaseStatus;

  /// No description provided for @supportCaseChange.
  ///
  /// In fr, this message translates to:
  /// **'Changer le statut'**
  String get supportCaseChange;

  /// No description provided for @supportCaseChangeBody.
  ///
  /// In fr, this message translates to:
  /// **'Passer ce dossier au statut « {status} » ? Le client sera averti.'**
  String supportCaseChangeBody(String status);

  /// No description provided for @supportCaseChangeConfirm.
  ///
  /// In fr, this message translates to:
  /// **'Confirmer'**
  String get supportCaseChangeConfirm;

  /// No description provided for @supportCaseAssign.
  ///
  /// In fr, this message translates to:
  /// **'Attribuer à un collègue'**
  String get supportCaseAssign;

  /// No description provided for @supportCaseAssignConfirm.
  ///
  /// In fr, this message translates to:
  /// **'Attribuer'**
  String get supportCaseAssignConfirm;

  /// No description provided for @supportCaseAssignBody.
  ///
  /// In fr, this message translates to:
  /// **'Confier ce dossier à {name} ? Cette personne sera seule responsable du dossier. L’agent précédent perdra sa place dans la discussion.'**
  String supportCaseAssignBody(String name);

  /// No description provided for @supportCaseNoAgent.
  ///
  /// In fr, this message translates to:
  /// **'Aucun collègue disponible'**
  String get supportCaseNoAgent;

  /// No description provided for @supportCaseSearch.
  ///
  /// In fr, this message translates to:
  /// **'Rechercher un collègue'**
  String get supportCaseSearch;

  /// No description provided for @supportCaseBack.
  ///
  /// In fr, this message translates to:
  /// **'Retour au dossier'**
  String get supportCaseBack;

  /// No description provided for @supportCaseOrder.
  ///
  /// In fr, this message translates to:
  /// **'Commande liée'**
  String get supportCaseOrder;

  /// No description provided for @supportCaseOrderDetails.
  ///
  /// In fr, this message translates to:
  /// **'Voir la commande'**
  String get supportCaseOrderDetails;

  /// No description provided for @supportCaseTotal.
  ///
  /// In fr, this message translates to:
  /// **'Total'**
  String get supportCaseTotal;

  /// No description provided for @supportCaseOrderPending.
  ///
  /// In fr, this message translates to:
  /// **'En attente'**
  String get supportCaseOrderPending;

  /// No description provided for @supportCaseOrderConfirmed.
  ///
  /// In fr, this message translates to:
  /// **'Confirmée'**
  String get supportCaseOrderConfirmed;

  /// No description provided for @supportCaseOrderPreparing.
  ///
  /// In fr, this message translates to:
  /// **'En préparation'**
  String get supportCaseOrderPreparing;

  /// No description provided for @supportCaseOrderReady.
  ///
  /// In fr, this message translates to:
  /// **'Prête'**
  String get supportCaseOrderReady;

  /// No description provided for @supportCaseOrderPickedUp.
  ///
  /// In fr, this message translates to:
  /// **'Récupérée'**
  String get supportCaseOrderPickedUp;

  /// No description provided for @supportCaseOrderTransit.
  ///
  /// In fr, this message translates to:
  /// **'En livraison'**
  String get supportCaseOrderTransit;

  /// No description provided for @supportCaseOrderDelivered.
  ///
  /// In fr, this message translates to:
  /// **'Livrée'**
  String get supportCaseOrderDelivered;

  /// No description provided for @supportCaseOrderCancelled.
  ///
  /// In fr, this message translates to:
  /// **'Annulée'**
  String get supportCaseOrderCancelled;

  /// No description provided for @supportCaseUnavailable.
  ///
  /// In fr, this message translates to:
  /// **'Impossible de charger le dossier.'**
  String get supportCaseUnavailable;

  /// No description provided for @supportCaseOrderUnavailable.
  ///
  /// In fr, this message translates to:
  /// **'Détails de la commande indisponibles.'**
  String get supportCaseOrderUnavailable;

  /// No description provided for @supportCaseDirectoryUnavailable.
  ///
  /// In fr, this message translates to:
  /// **'Impossible de charger les collègues.'**
  String get supportCaseDirectoryUnavailable;

  /// No description provided for @supportCaseSaveFailed.
  ///
  /// In fr, this message translates to:
  /// **'Modification impossible. Actualise le dossier avant de réessayer.'**
  String get supportCaseSaveFailed;

  /// No description provided for @supportCaseDenied.
  ///
  /// In fr, this message translates to:
  /// **'Ton compte ne dispose pas des droits nécessaires.'**
  String get supportCaseDenied;

  /// No description provided for @supportCaseStale.
  ///
  /// In fr, this message translates to:
  /// **'Ce dossier a changé. Vérifie les informations avant de réessayer.'**
  String get supportCaseStale;

  /// No description provided for @supportCaseRefresh.
  ///
  /// In fr, this message translates to:
  /// **'Actualiser le dossier'**
  String get supportCaseRefresh;

  /// No description provided for @supportCaseClose.
  ///
  /// In fr, this message translates to:
  /// **'Fermer la fiche'**
  String get supportCaseClose;

  /// No description provided for @supportCaseAdmin.
  ///
  /// In fr, this message translates to:
  /// **'Administration'**
  String get supportCaseAdmin;

  /// No description provided for @supportCaseSupport.
  ///
  /// In fr, this message translates to:
  /// **'Support'**
  String get supportCaseSupport;

  /// No description provided for @supportCaseSuperAdmin.
  ///
  /// In fr, this message translates to:
  /// **'Super-administration'**
  String get supportCaseSuperAdmin;

  /// No description provided for @inboxToolsAll.
  ///
  /// In fr, this message translates to:
  /// **'Toutes'**
  String get inboxToolsAll;

  /// No description provided for @inboxToolsUnread.
  ///
  /// In fr, this message translates to:
  /// **'Non lues'**
  String get inboxToolsUnread;

  /// No description provided for @inboxToolsUnclaimed.
  ///
  /// In fr, this message translates to:
  /// **'Non assignées'**
  String get inboxToolsUnclaimed;

  /// No description provided for @inboxToolsMine.
  ///
  /// In fr, this message translates to:
  /// **'À moi'**
  String get inboxToolsMine;

  /// No description provided for @inboxToolsArchived.
  ///
  /// In fr, this message translates to:
  /// **'Archivées'**
  String get inboxToolsArchived;

  /// No description provided for @inboxToolsMuted.
  ///
  /// In fr, this message translates to:
  /// **'En sourdine'**
  String get inboxToolsMuted;

  /// No description provided for @inboxToolsDrafts.
  ///
  /// In fr, this message translates to:
  /// **'Brouillons'**
  String get inboxToolsDrafts;

  /// No description provided for @inboxToolsFilters.
  ///
  /// In fr, this message translates to:
  /// **'Filtrer les discussions'**
  String get inboxToolsFilters;

  /// No description provided for @inboxToolsArchive.
  ///
  /// In fr, this message translates to:
  /// **'Archiver'**
  String get inboxToolsArchive;

  /// No description provided for @inboxToolsUnarchive.
  ///
  /// In fr, this message translates to:
  /// **'Désarchiver'**
  String get inboxToolsUnarchive;

  /// No description provided for @inboxToolsMarkRead.
  ///
  /// In fr, this message translates to:
  /// **'Marquer comme lu'**
  String get inboxToolsMarkRead;

  /// No description provided for @inboxToolsMarkUnread.
  ///
  /// In fr, this message translates to:
  /// **'Marquer comme non lu'**
  String get inboxToolsMarkUnread;

  /// No description provided for @inboxToolsMute.
  ///
  /// In fr, this message translates to:
  /// **'Mettre en sourdine'**
  String get inboxToolsMute;

  /// No description provided for @inboxToolsUnmute.
  ///
  /// In fr, this message translates to:
  /// **'Réactiver les notifications'**
  String get inboxToolsUnmute;

  /// No description provided for @inboxToolsRemove.
  ///
  /// In fr, this message translates to:
  /// **'Retirer de ma liste'**
  String get inboxToolsRemove;

  /// No description provided for @inboxToolsRemoveTitle.
  ///
  /// In fr, this message translates to:
  /// **'Retirer de ma liste ?'**
  String get inboxToolsRemoveTitle;

  /// No description provided for @inboxToolsRemoveBody.
  ///
  /// In fr, this message translates to:
  /// **'Les discussions seront masquées sur cet appareil et réapparaîtront au prochain message. Les messages resteront accessibles aux autres participants.'**
  String get inboxToolsRemoveBody;

  /// No description provided for @inboxToolsConfirmRemove.
  ///
  /// In fr, this message translates to:
  /// **'Retirer'**
  String get inboxToolsConfirmRemove;

  /// No description provided for @inboxToolsSelect.
  ///
  /// In fr, this message translates to:
  /// **'Sélectionner'**
  String get inboxToolsSelect;

  /// No description provided for @inboxToolsSelectAll.
  ///
  /// In fr, this message translates to:
  /// **'Tout sélectionner'**
  String get inboxToolsSelectAll;

  /// No description provided for @inboxToolsSelectNone.
  ///
  /// In fr, this message translates to:
  /// **'Tout désélectionner'**
  String get inboxToolsSelectNone;

  /// No description provided for @inboxToolsSelection.
  ///
  /// In fr, this message translates to:
  /// **'Sélection ({count})'**
  String inboxToolsSelection(int count);

  /// No description provided for @inboxToolsActions.
  ///
  /// In fr, this message translates to:
  /// **'Autres actions'**
  String get inboxToolsActions;

  /// No description provided for @inboxToolsNoResults.
  ///
  /// In fr, this message translates to:
  /// **'Aucune discussion trouvée'**
  String get inboxToolsNoResults;

  /// No description provided for @inboxToolsClearFilters.
  ///
  /// In fr, this message translates to:
  /// **'Effacer les filtres'**
  String get inboxToolsClearFilters;

  /// No description provided for @inboxToolsDraft.
  ///
  /// In fr, this message translates to:
  /// **'Brouillon'**
  String get inboxToolsDraft;

  /// No description provided for @inboxToolsTyping.
  ///
  /// In fr, this message translates to:
  /// **'écrit…'**
  String get inboxToolsTyping;

  /// No description provided for @inboxToolsSaveFailed.
  ///
  /// In fr, this message translates to:
  /// **'Impossible d’enregistrer cette modification sur cet appareil.'**
  String get inboxToolsSaveFailed;

  /// No description provided for @inboxToolsArchivedCount.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{Discussion archivée} other{{count} discussions archivées}}'**
  String inboxToolsArchivedCount(int count);

  /// No description provided for @inboxToolsUnarchivedCount.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{Discussion désarchivée} other{{count} discussions désarchivées}}'**
  String inboxToolsUnarchivedCount(int count);

  /// No description provided for @inboxToolsUndo.
  ///
  /// In fr, this message translates to:
  /// **'Annuler'**
  String get inboxToolsUndo;

  /// No description provided for @inboxToolsReadFailed.
  ///
  /// In fr, this message translates to:
  /// **'Certaines discussions n’ont pas pu être marquées comme lues. Réessaie.'**
  String get inboxToolsReadFailed;

  /// No description provided for @inboxToolsSearch.
  ///
  /// In fr, this message translates to:
  /// **'Rechercher dans tous les messages'**
  String get inboxToolsSearch;

  /// No description provided for @inboxToolsUnavailable.
  ///
  /// In fr, this message translates to:
  /// **'Discussions indisponibles'**
  String get inboxToolsUnavailable;

  /// No description provided for @inboxPin.
  ///
  /// In fr, this message translates to:
  /// **'Épingler'**
  String get inboxPin;

  /// No description provided for @inboxUnpin.
  ///
  /// In fr, this message translates to:
  /// **'Désépingler'**
  String get inboxUnpin;

  /// No description provided for @inboxPinnedConversation.
  ///
  /// In fr, this message translates to:
  /// **'Discussion épinglée'**
  String get inboxPinnedConversation;

  /// No description provided for @inboxPinnedSection.
  ///
  /// In fr, this message translates to:
  /// **'Épinglées'**
  String get inboxPinnedSection;

  /// No description provided for @inboxPinnedEmpty.
  ///
  /// In fr, this message translates to:
  /// **'Aucune discussion épinglée'**
  String get inboxPinnedEmpty;

  /// No description provided for @threadToolsSearch.
  ///
  /// In fr, this message translates to:
  /// **'Rechercher'**
  String get threadToolsSearch;

  /// No description provided for @threadToolsFind.
  ///
  /// In fr, this message translates to:
  /// **'Rechercher dans la discussion'**
  String get threadToolsFind;

  /// No description provided for @threadToolsDate.
  ///
  /// In fr, this message translates to:
  /// **'Rechercher par date'**
  String get threadToolsDate;

  /// No description provided for @threadToolsRecent.
  ///
  /// In fr, this message translates to:
  /// **'Messages enregistrés sur cet appareil. Ouvrez une discussion pour rechercher plus loin.'**
  String get threadToolsRecent;

  /// No description provided for @threadToolsPrevious.
  ///
  /// In fr, this message translates to:
  /// **'Plus ancien'**
  String get threadToolsPrevious;

  /// No description provided for @threadToolsNext.
  ///
  /// In fr, this message translates to:
  /// **'Plus récent'**
  String get threadToolsNext;

  /// No description provided for @threadToolsOlder.
  ///
  /// In fr, this message translates to:
  /// **'Chercher plus loin'**
  String get threadToolsOlder;

  /// No description provided for @threadToolsEmpty.
  ///
  /// In fr, this message translates to:
  /// **'Aucun résultat'**
  String get threadToolsEmpty;

  /// No description provided for @threadToolsMissing.
  ///
  /// In fr, this message translates to:
  /// **'Message introuvable dans l’historique accessible.'**
  String get threadToolsMissing;

  /// No description provided for @threadToolsBottom.
  ///
  /// In fr, this message translates to:
  /// **'Aller au dernier message'**
  String get threadToolsBottom;

  /// No description provided for @threadToolsUnread.
  ///
  /// In fr, this message translates to:
  /// **'Messages non lus'**
  String get threadToolsUnread;

  /// No description provided for @threadToolsHistoryError.
  ///
  /// In fr, this message translates to:
  /// **'Historique indisponible. Réessayer'**
  String get threadToolsHistoryError;

  /// No description provided for @threadToolsAll.
  ///
  /// In fr, this message translates to:
  /// **'Tout'**
  String get threadToolsAll;

  /// No description provided for @threadToolsChats.
  ///
  /// In fr, this message translates to:
  /// **'Discussions'**
  String get threadToolsChats;

  /// No description provided for @threadToolsPhotos.
  ///
  /// In fr, this message translates to:
  /// **'Photos'**
  String get threadToolsPhotos;

  /// No description provided for @threadToolsVideos.
  ///
  /// In fr, this message translates to:
  /// **'Vidéos'**
  String get threadToolsVideos;

  /// No description provided for @threadToolsLocations.
  ///
  /// In fr, this message translates to:
  /// **'Positions'**
  String get threadToolsLocations;

  /// No description provided for @threadToolsVoice.
  ///
  /// In fr, this message translates to:
  /// **'Vocaux'**
  String get threadToolsVoice;

  /// No description provided for @threadToolsDocuments.
  ///
  /// In fr, this message translates to:
  /// **'Documents'**
  String get threadToolsDocuments;

  /// No description provided for @threadToolsLinks.
  ///
  /// In fr, this message translates to:
  /// **'Liens'**
  String get threadToolsLinks;

  /// No description provided for @threadToolsFavorites.
  ///
  /// In fr, this message translates to:
  /// **'Favoris'**
  String get threadToolsFavorites;

  /// No description provided for @threadToolsStar.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter aux favoris'**
  String get threadToolsStar;

  /// No description provided for @threadToolsUnstar.
  ///
  /// In fr, this message translates to:
  /// **'Retirer des favoris'**
  String get threadToolsUnstar;

  /// No description provided for @threadToolsPin.
  ///
  /// In fr, this message translates to:
  /// **'Épingler pour moi'**
  String get threadToolsPin;

  /// No description provided for @threadToolsUnpin.
  ///
  /// In fr, this message translates to:
  /// **'Désépingler'**
  String get threadToolsUnpin;

  /// No description provided for @threadToolsPinned.
  ///
  /// In fr, this message translates to:
  /// **'Message épinglé'**
  String get threadToolsPinned;

  /// No description provided for @threadToolsInfo.
  ///
  /// In fr, this message translates to:
  /// **'Infos du message'**
  String get threadToolsInfo;

  /// No description provided for @threadToolsSent.
  ///
  /// In fr, this message translates to:
  /// **'Envoyé'**
  String get threadToolsSent;

  /// No description provided for @threadToolsDelivered.
  ///
  /// In fr, this message translates to:
  /// **'Distribué'**
  String get threadToolsDelivered;

  /// No description provided for @threadToolsRead.
  ///
  /// In fr, this message translates to:
  /// **'Lu'**
  String get threadToolsRead;

  /// No description provided for @threadToolsForwarded.
  ///
  /// In fr, this message translates to:
  /// **'Transféré'**
  String get threadToolsForwarded;

  /// No description provided for @threadToolsProfile.
  ///
  /// In fr, this message translates to:
  /// **'Voir le contact'**
  String get threadToolsProfile;

  /// No description provided for @threadToolsMedia.
  ///
  /// In fr, this message translates to:
  /// **'Médias, liens et documents'**
  String get threadToolsMedia;

  /// No description provided for @threadToolsRefresh.
  ///
  /// In fr, this message translates to:
  /// **'Actualiser la discussion'**
  String get threadToolsRefresh;

  /// No description provided for @threadToolsUnmute.
  ///
  /// In fr, this message translates to:
  /// **'Réactiver les notifications'**
  String get threadToolsUnmute;

  /// No description provided for @threadToolsMute.
  ///
  /// In fr, this message translates to:
  /// **'Mettre en sourdine'**
  String get threadToolsMute;

  /// No description provided for @threadToolsSave.
  ///
  /// In fr, this message translates to:
  /// **'Enregistrer'**
  String get threadToolsSave;

  /// No description provided for @threadToolsFailed.
  ///
  /// In fr, this message translates to:
  /// **'Action impossible. Réessayez.'**
  String get threadToolsFailed;

  /// No description provided for @threadToolsOrders.
  ///
  /// In fr, this message translates to:
  /// **'Commandes liées'**
  String get threadToolsOrders;

  /// No description provided for @threadToolsCopy.
  ///
  /// In fr, this message translates to:
  /// **'Copier'**
  String get threadToolsCopy;

  /// No description provided for @threadToolsCopied.
  ///
  /// In fr, this message translates to:
  /// **'Copié'**
  String get threadToolsCopied;

  /// No description provided for @threadToolsTicket.
  ///
  /// In fr, this message translates to:
  /// **'Gérer la demande'**
  String get threadToolsTicket;

  /// No description provided for @threadToolsNote.
  ///
  /// In fr, this message translates to:
  /// **'Note privée'**
  String get threadToolsNote;

  /// No description provided for @threadToolsPrivate.
  ///
  /// In fr, this message translates to:
  /// **'Uniquement sur cet appareil et pour ce compte. Invisible du client et des autres agents.'**
  String get threadToolsPrivate;

  /// No description provided for @threadToolsReminder.
  ///
  /// In fr, this message translates to:
  /// **'Programmer un rappel'**
  String get threadToolsReminder;

  /// No description provided for @threadToolsClearReminder.
  ///
  /// In fr, this message translates to:
  /// **'Annuler le rappel'**
  String get threadToolsClearReminder;

  /// No description provided for @threadToolsReminderBody.
  ///
  /// In fr, this message translates to:
  /// **'Une discussion est à suivre. Ouvrez 01 Chat.'**
  String get threadToolsReminderBody;

  /// No description provided for @threadToolsReminderSet.
  ///
  /// In fr, this message translates to:
  /// **'Rappel programmé'**
  String get threadToolsReminderSet;

  /// No description provided for @threadToolsReminderError.
  ///
  /// In fr, this message translates to:
  /// **'Choisissez une date future et vérifiez les autorisations de notification.'**
  String get threadToolsReminderError;

  /// No description provided for @threadToolsLastPosition.
  ///
  /// In fr, this message translates to:
  /// **'Dernière position'**
  String get threadToolsLastPosition;

  /// No description provided for @threadToolsLive.
  ///
  /// In fr, this message translates to:
  /// **'Position en direct'**
  String get threadToolsLive;

  /// No description provided for @threadToolsLiveConfirm.
  ///
  /// In fr, this message translates to:
  /// **'Pendant 15 minutes, ce message sera actualisé si vous vous déplacez. Le partage s’arrête en quittant la discussion ou en arrière-plan. La dernière position restera visible.'**
  String get threadToolsLiveConfirm;

  /// No description provided for @threadToolsStop.
  ///
  /// In fr, this message translates to:
  /// **'Arrêter'**
  String get threadToolsStop;

  /// No description provided for @threadToolsLiveActive.
  ///
  /// In fr, this message translates to:
  /// **'Partage de position en cours'**
  String get threadToolsLiveActive;

  /// No description provided for @threadToolsLiveFailed.
  ///
  /// In fr, this message translates to:
  /// **'Partage interrompu. La dernière position envoyée reste visible.'**
  String get threadToolsLiveFailed;

  /// No description provided for @threadToolsReply.
  ///
  /// In fr, this message translates to:
  /// **'Répondre'**
  String get threadToolsReply;

  /// No description provided for @threadToolsEdit.
  ///
  /// In fr, this message translates to:
  /// **'Modifier'**
  String get threadToolsEdit;

  /// No description provided for @threadToolsDelete.
  ///
  /// In fr, this message translates to:
  /// **'Supprimer'**
  String get threadToolsDelete;

  /// No description provided for @threadToolsMore.
  ///
  /// In fr, this message translates to:
  /// **'Plus d’options'**
  String get threadToolsMore;

  /// No description provided for @threadToolsSaveFailed.
  ///
  /// In fr, this message translates to:
  /// **'Impossible d’enregistrer sur cet appareil.'**
  String get threadToolsSaveFailed;

  /// No description provided for @threadToolsAgent.
  ///
  /// In fr, this message translates to:
  /// **'Agent assigné'**
  String get threadToolsAgent;

  /// No description provided for @inboxChatUnavailable.
  ///
  /// In fr, this message translates to:
  /// **'Support et messages directs indisponibles · Toucher pour réessayer'**
  String get inboxChatUnavailable;

  /// No description provided for @inboxWattisendOffline.
  ///
  /// In fr, this message translates to:
  /// **'Wattisend hors connexion · Toucher pour réessayer'**
  String get inboxWattisendOffline;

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

  /// No description provided for @composeToolsReminderChannel.
  ///
  /// In fr, this message translates to:
  /// **'Rappels de suivi'**
  String get composeToolsReminderChannel;

  /// No description provided for @composeToolsReminderShort.
  ///
  /// In fr, this message translates to:
  /// **'Dans 15 minutes'**
  String get composeToolsReminderShort;

  /// No description provided for @composeToolsReminderHour.
  ///
  /// In fr, this message translates to:
  /// **'Dans une heure'**
  String get composeToolsReminderHour;

  /// No description provided for @composeToolsReminderTomorrow.
  ///
  /// In fr, this message translates to:
  /// **'Demain à 9 h'**
  String get composeToolsReminderTomorrow;

  /// No description provided for @composeToolsReminderCustom.
  ///
  /// In fr, this message translates to:
  /// **'Choisir une date et une heure'**
  String get composeToolsReminderCustom;

  /// No description provided for @composeToolsReminderCleared.
  ///
  /// In fr, this message translates to:
  /// **'Rappel annulé'**
  String get composeToolsReminderCleared;

  /// No description provided for @composeToolsReminderPermission.
  ///
  /// In fr, this message translates to:
  /// **'Autorisez les notifications de 01 Chat dans les réglages de votre téléphone.'**
  String get composeToolsReminderPermission;

  /// No description provided for @composeToolsReminderUnavailable.
  ///
  /// In fr, this message translates to:
  /// **'Les rappels sont disponibles sur Android et iOS.'**
  String get composeToolsReminderUnavailable;

  /// No description provided for @composeToolsMenu.
  ///
  /// In fr, this message translates to:
  /// **'Émojis et mise en forme'**
  String get composeToolsMenu;

  /// No description provided for @composeToolsQuick.
  ///
  /// In fr, this message translates to:
  /// **'Réponses rapides'**
  String get composeToolsQuick;

  /// No description provided for @composeToolsBold.
  ///
  /// In fr, this message translates to:
  /// **'Gras'**
  String get composeToolsBold;

  /// No description provided for @composeToolsItalic.
  ///
  /// In fr, this message translates to:
  /// **'Italique'**
  String get composeToolsItalic;

  /// No description provided for @composeToolsStrike.
  ///
  /// In fr, this message translates to:
  /// **'Barré'**
  String get composeToolsStrike;

  /// No description provided for @composeToolsHelloKey.
  ///
  /// In fr, this message translates to:
  /// **'/bonjour'**
  String get composeToolsHelloKey;

  /// No description provided for @composeToolsHello.
  ///
  /// In fr, this message translates to:
  /// **'Bonjour, comment puis-je vous aider ?'**
  String get composeToolsHello;

  /// No description provided for @composeToolsOrderKey.
  ///
  /// In fr, this message translates to:
  /// **'/commande'**
  String get composeToolsOrderKey;

  /// No description provided for @composeToolsOrder.
  ///
  /// In fr, this message translates to:
  /// **'Pouvez-vous me communiquer votre numéro de commande, s’il vous plaît ?'**
  String get composeToolsOrder;

  /// No description provided for @composeToolsAddressKey.
  ///
  /// In fr, this message translates to:
  /// **'/adresse'**
  String get composeToolsAddressKey;

  /// No description provided for @composeToolsAddress.
  ///
  /// In fr, this message translates to:
  /// **'Pouvez-vous préciser votre adresse et partager un point de repère pour la livraison ?'**
  String get composeToolsAddress;

  /// No description provided for @composeToolsDelayKey.
  ///
  /// In fr, this message translates to:
  /// **'/delai'**
  String get composeToolsDelayKey;

  /// No description provided for @composeToolsDelay.
  ///
  /// In fr, this message translates to:
  /// **'Désolé pour l’attente. Je vérifie où en est votre commande et je reviens vers vous.'**
  String get composeToolsDelay;

  /// No description provided for @composeToolsThanksKey.
  ///
  /// In fr, this message translates to:
  /// **'/merci'**
  String get composeToolsThanksKey;

  /// No description provided for @composeToolsThanks.
  ///
  /// In fr, this message translates to:
  /// **'Merci pour votre retour. Bonne journée !'**
  String get composeToolsThanks;

  /// No description provided for @composeToolsContact.
  ///
  /// In fr, this message translates to:
  /// **'Contact'**
  String get composeToolsContact;

  /// No description provided for @composeToolsNoContact.
  ///
  /// In fr, this message translates to:
  /// **'Aucun contact à envoyer'**
  String get composeToolsNoContact;

  /// No description provided for @contactCardTitle.
  ///
  /// In fr, this message translates to:
  /// **'Envoyer un contact'**
  String get contactCardTitle;

  /// No description provided for @contactCardChooseNumber.
  ///
  /// In fr, this message translates to:
  /// **'Choisissez le numéro à envoyer'**
  String get contactCardChooseNumber;

  /// No description provided for @contactCardMessage.
  ///
  /// In fr, this message translates to:
  /// **'Message'**
  String get contactCardMessage;

  /// No description provided for @contactCardCall.
  ///
  /// In fr, this message translates to:
  /// **'Appeler'**
  String get contactCardCall;

  /// No description provided for @contactCardSelected.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, one{{count} contact} other{{count} contacts}}'**
  String contactCardSelected(int count);

  /// No description provided for @contactCardSendCount.
  ///
  /// In fr, this message translates to:
  /// **'Envoyer ({count})'**
  String contactCardSendCount(int count);

  /// No description provided for @contactCardRemove.
  ///
  /// In fr, this message translates to:
  /// **'Retirer {name}'**
  String contactCardRemove(String name);

  /// Shown instead of the number when a contact has several
  ///
  /// In fr, this message translates to:
  /// **'{count} numéros'**
  String contactCardNumbers(int count);

  /// No description provided for @composeToolsLive.
  ///
  /// In fr, this message translates to:
  /// **'Position en direct'**
  String get composeToolsLive;

  /// No description provided for @composeToolsScan.
  ///
  /// In fr, this message translates to:
  /// **'Scanner en PDF'**
  String get composeToolsScan;

  /// No description provided for @composeToolsScanFailed.
  ///
  /// In fr, this message translates to:
  /// **'Impossible de préparer le PDF. Reprenez la photo.'**
  String get composeToolsScanFailed;

  /// No description provided for @composeToolsScanning.
  ///
  /// In fr, this message translates to:
  /// **'Préparation du PDF…'**
  String get composeToolsScanning;

  /// No description provided for @composeToolsPreview.
  ///
  /// In fr, this message translates to:
  /// **'Aperçu'**
  String get composeToolsPreview;

  /// No description provided for @composeToolsPhotoQuality.
  ///
  /// In fr, this message translates to:
  /// **'Qualité des photos'**
  String get composeToolsPhotoQuality;

  /// No description provided for @composeToolsOriginal.
  ///
  /// In fr, this message translates to:
  /// **'Haute qualité'**
  String get composeToolsOriginal;

  /// No description provided for @composeToolsStandard.
  ///
  /// In fr, this message translates to:
  /// **'Économie de données'**
  String get composeToolsStandard;

  /// No description provided for @composeToolsOriginalDescription.
  ///
  /// In fr, this message translates to:
  /// **'Photos originales ou retouchées en haute résolution'**
  String get composeToolsOriginalDescription;

  /// No description provided for @composeToolsStandardDescription.
  ///
  /// In fr, this message translates to:
  /// **'Réduire les grandes photos à 1 280 px'**
  String get composeToolsStandardDescription;

  /// No description provided for @composeToolsCaption.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter une légende'**
  String get composeToolsCaption;

  /// No description provided for @composeToolsComment.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter un commentaire'**
  String get composeToolsComment;

  /// No description provided for @composeToolsAddComment.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter un commentaire au transfert'**
  String get composeToolsAddComment;

  /// No description provided for @chatAttachTitle.
  ///
  /// In fr, this message translates to:
  /// **'Joindre'**
  String get chatAttachTitle;

  /// No description provided for @chatAttachPhotoLibrary.
  ///
  /// In fr, this message translates to:
  /// **'Photothèque'**
  String get chatAttachPhotoLibrary;

  /// No description provided for @chatAttachCamera.
  ///
  /// In fr, this message translates to:
  /// **'Prendre une photo'**
  String get chatAttachCamera;

  /// No description provided for @chatMessageDeleted.
  ///
  /// In fr, this message translates to:
  /// **'Message supprimé'**
  String get chatMessageDeleted;

  /// No description provided for @chatMessageEdited.
  ///
  /// In fr, this message translates to:
  /// **'Modifié'**
  String get chatMessageEdited;

  /// No description provided for @callTraceVoice.
  ///
  /// In fr, this message translates to:
  /// **'Appel vocal'**
  String get callTraceVoice;

  /// No description provided for @callTraceMissed.
  ///
  /// In fr, this message translates to:
  /// **'Appel vocal manqué'**
  String get callTraceMissed;

  /// No description provided for @callTraceCallBack.
  ///
  /// In fr, this message translates to:
  /// **'Touchez pour rappeler'**
  String get callTraceCallBack;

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

  /// No description provided for @chatShowMore.
  ///
  /// In fr, this message translates to:
  /// **'Voir plus'**
  String get chatShowMore;

  /// No description provided for @chatShowLess.
  ///
  /// In fr, this message translates to:
  /// **'Voir moins'**
  String get chatShowLess;

  /// No description provided for @chatGoogleMaps.
  ///
  /// In fr, this message translates to:
  /// **'Google Maps'**
  String get chatGoogleMaps;

  /// No description provided for @chatPhoneWhatsApp.
  ///
  /// In fr, this message translates to:
  /// **'WhatsApp'**
  String get chatPhoneWhatsApp;

  /// No description provided for @chatPhoneDialer.
  ///
  /// In fr, this message translates to:
  /// **'Téléphone'**
  String get chatPhoneDialer;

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

  /// No description provided for @chatMediaSavedToGallery.
  ///
  /// In fr, this message translates to:
  /// **'Enregistré dans vos photos.'**
  String get chatMediaSavedToGallery;

  /// No description provided for @chatGalleryDenied.
  ///
  /// In fr, this message translates to:
  /// **'Autorisez 01 Chat à ajouter des photos dans les Réglages, puis réessayez.'**
  String get chatGalleryDenied;

  /// No description provided for @chatImageSave.
  ///
  /// In fr, this message translates to:
  /// **'Télécharger l’image'**
  String get chatImageSave;

  /// No description provided for @chatImageRetry.
  ///
  /// In fr, this message translates to:
  /// **'Télécharger'**
  String get chatImageRetry;

  /// No description provided for @settingsAutoSavePhotos.
  ///
  /// In fr, this message translates to:
  /// **'Enregistrer les photos reçues'**
  String get settingsAutoSavePhotos;

  /// No description provided for @settingsDiscussionSounds.
  ///
  /// In fr, this message translates to:
  /// **'Sons des discussions'**
  String get settingsDiscussionSounds;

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

  /// No description provided for @voiceToolsRecord.
  ///
  /// In fr, this message translates to:
  /// **'Enregistrer une note vocale'**
  String get voiceToolsRecord;

  /// No description provided for @voiceToolsDiscard.
  ///
  /// In fr, this message translates to:
  /// **'Supprimer l’enregistrement'**
  String get voiceToolsDiscard;

  /// No description provided for @voiceToolsStopped.
  ///
  /// In fr, this message translates to:
  /// **'Enregistrement interrompu. Réessayez.'**
  String get voiceToolsStopped;

  /// No description provided for @voiceToolsFailed.
  ///
  /// In fr, this message translates to:
  /// **'Impossible d’enregistrer la note vocale. Réessayez.'**
  String get voiceToolsFailed;

  /// No description provided for @voiceToolsPermission.
  ///
  /// In fr, this message translates to:
  /// **'Autorisez le microphone pour enregistrer une note vocale.'**
  String get voiceToolsPermission;

  /// No description provided for @voiceToolsTooShort.
  ///
  /// In fr, this message translates to:
  /// **'Note trop courte. Enregistrez au moins une seconde.'**
  String get voiceToolsTooShort;

  /// No description provided for @voiceToolsSlideCancel.
  ///
  /// In fr, this message translates to:
  /// **'Glisser pour annuler'**
  String get voiceToolsSlideCancel;

  /// No description provided for @voiceToolsLock.
  ///
  /// In fr, this message translates to:
  /// **'Verrouiller'**
  String get voiceToolsLock;

  /// No description provided for @voiceToolsPause.
  ///
  /// In fr, this message translates to:
  /// **'Suspendre l’enregistrement'**
  String get voiceToolsPause;

  /// No description provided for @voiceToolsResume.
  ///
  /// In fr, this message translates to:
  /// **'Reprendre l’enregistrement'**
  String get voiceToolsResume;

  /// No description provided for @voiceToolsReview.
  ///
  /// In fr, this message translates to:
  /// **'Terminer et écouter'**
  String get voiceToolsReview;

  /// No description provided for @voiceToolsSend.
  ///
  /// In fr, this message translates to:
  /// **'Envoyer la note vocale'**
  String get voiceToolsSend;

  /// No description provided for @voiceToolsSpeed.
  ///
  /// In fr, this message translates to:
  /// **'Vitesse de lecture'**
  String get voiceToolsSpeed;

  /// No description provided for @voiceToolsSpeedOneHalf.
  ///
  /// In fr, this message translates to:
  /// **'1,5×'**
  String get voiceToolsSpeedOneHalf;

  /// No description provided for @voiceToolsSpeedNormal.
  ///
  /// In fr, this message translates to:
  /// **'1×'**
  String get voiceToolsSpeedNormal;

  /// No description provided for @voiceToolsSpeedDouble.
  ///
  /// In fr, this message translates to:
  /// **'2×'**
  String get voiceToolsSpeedDouble;

  /// No description provided for @voiceToolsNote.
  ///
  /// In fr, this message translates to:
  /// **'Note vocale'**
  String get voiceToolsNote;

  /// No description provided for @voiceToolsStop.
  ///
  /// In fr, this message translates to:
  /// **'Fermer le lecteur'**
  String get voiceToolsStop;

  /// No description provided for @voiceToolsUnavailable.
  ///
  /// In fr, this message translates to:
  /// **'Audio indisponible'**
  String get voiceToolsUnavailable;

  /// No description provided for @voiceToolsRetry.
  ///
  /// In fr, this message translates to:
  /// **'Réessayer la lecture'**
  String get voiceToolsRetry;

  /// No description provided for @voiceToolsPauseAudio.
  ///
  /// In fr, this message translates to:
  /// **'Mettre en pause'**
  String get voiceToolsPauseAudio;

  /// No description provided for @voiceToolsPlayAudio.
  ///
  /// In fr, this message translates to:
  /// **'Lire la note vocale'**
  String get voiceToolsPlayAudio;

  /// No description provided for @voiceToolsTranscribe.
  ///
  /// In fr, this message translates to:
  /// **'Transcrire'**
  String get voiceToolsTranscribe;

  /// No description provided for @voiceToolsHide.
  ///
  /// In fr, this message translates to:
  /// **'Masquer'**
  String get voiceToolsHide;

  /// No description provided for @voiceToolsShow.
  ///
  /// In fr, this message translates to:
  /// **'Afficher la transcription'**
  String get voiceToolsShow;

  /// No description provided for @voiceToolsWorking.
  ///
  /// In fr, this message translates to:
  /// **'Transcription sur l’appareil…'**
  String get voiceToolsWorking;

  /// No description provided for @voiceToolsTranscriptFailed.
  ///
  /// In fr, this message translates to:
  /// **'Transcription indisponible sur cet appareil.'**
  String get voiceToolsTranscriptFailed;

  /// No description provided for @voiceToolsTranscriptLabel.
  ///
  /// In fr, this message translates to:
  /// **'Transcription automatique'**
  String get voiceToolsTranscriptLabel;

  /// No description provided for @voiceToolsModelTitle.
  ///
  /// In fr, this message translates to:
  /// **'Activer la transcription hors ligne ?'**
  String get voiceToolsModelTitle;

  /// No description provided for @voiceToolsModelNotice.
  ///
  /// In fr, this message translates to:
  /// **'Télécharger le modèle français de Vosk depuis alphacephei.com (43 Mo, environ 70 Mo une fois installé) ? Vos notes vocales restent sur cet appareil. Les transcriptions automatiques peuvent contenir des erreurs.'**
  String get voiceToolsModelNotice;

  /// No description provided for @voiceToolsModelDownload.
  ///
  /// In fr, this message translates to:
  /// **'Télécharger'**
  String get voiceToolsModelDownload;

  /// No description provided for @voiceToolsModelWorking.
  ///
  /// In fr, this message translates to:
  /// **'Téléchargement du modèle…'**
  String get voiceToolsModelWorking;

  /// No description provided for @voiceToolsModelFailed.
  ///
  /// In fr, this message translates to:
  /// **'Téléchargement impossible. Vérifiez la connexion et l’espace disponible.'**
  String get voiceToolsModelFailed;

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
  /// **'Partenaires'**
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
  /// **'Partenaire'**
  String get contactsKindVendor;

  /// No description provided for @contactsKindClient.
  ///
  /// In fr, this message translates to:
  /// **'Client'**
  String get contactsKindClient;

  /// No description provided for @contactsKindWattisend.
  ///
  /// In fr, this message translates to:
  /// **'Wattisend'**
  String get contactsKindWattisend;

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

  /// No description provided for @chatForwardSelect.
  ///
  /// In fr, this message translates to:
  /// **'Sélectionner'**
  String get chatForwardSelect;

  /// No description provided for @chatForward.
  ///
  /// In fr, this message translates to:
  /// **'Transférer'**
  String get chatForward;

  /// No description provided for @chatForwardCount.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, one{1 message sélectionné} other{{count} messages sélectionnés}}'**
  String chatForwardCount(int count);

  /// No description provided for @chatForwardToMany.
  ///
  /// In fr, this message translates to:
  /// **'Transférer à {count} destinataires'**
  String chatForwardToMany(int count);

  /// No description provided for @chatForwardPartial.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, one{Envoi incomplet pour 1 destinataire.} other{Envoi incomplet pour {count} destinataires.}}'**
  String chatForwardPartial(int count);

  /// No description provided for @chatForwardTitle.
  ///
  /// In fr, this message translates to:
  /// **'Transférer vers…'**
  String get chatForwardTitle;

  /// No description provided for @chatForwardSearch.
  ///
  /// In fr, this message translates to:
  /// **'Nom, téléphone ou commande'**
  String get chatForwardSearch;

  /// No description provided for @chatForwardEmpty.
  ///
  /// In fr, this message translates to:
  /// **'Aucun destinataire trouvé'**
  String get chatForwardEmpty;

  /// No description provided for @chatForwardStarted.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, one{Transfert en cours…} other{Transfert en cours vers {count} destinataires…}}'**
  String chatForwardStarted(int count);

  /// No description provided for @chatForwardIncomplete.
  ///
  /// In fr, this message translates to:
  /// **'Des messages transférés ne sont pas partis. Ouvrez la conversation pour réessayer.'**
  String get chatForwardIncomplete;

  /// No description provided for @chatForwardLost.
  ///
  /// In fr, this message translates to:
  /// **'Le transfert n’a pas pu se faire. Vérifiez la connexion, puis transférez à nouveau.'**
  String get chatForwardLost;

  /// No description provided for @chatForwardFailed.
  ///
  /// In fr, this message translates to:
  /// **'Le transfert s’est interrompu. Réessayez pour envoyer les messages restants.'**
  String get chatForwardFailed;

  /// No description provided for @chatPhotoPreview.
  ///
  /// In fr, this message translates to:
  /// **'Aperçu photo'**
  String get chatPhotoPreview;

  /// No description provided for @chatPhotoEdit.
  ///
  /// In fr, this message translates to:
  /// **'Modifier la photo'**
  String get chatPhotoEdit;

  /// No description provided for @chatPhotoApply.
  ///
  /// In fr, this message translates to:
  /// **'Appliquer les modifications'**
  String get chatPhotoApply;

  /// No description provided for @chatPhotoUndo.
  ///
  /// In fr, this message translates to:
  /// **'Annuler la dernière modification'**
  String get chatPhotoUndo;

  /// No description provided for @chatPhotoSend.
  ///
  /// In fr, this message translates to:
  /// **'Envoyer'**
  String get chatPhotoSend;

  /// No description provided for @chatPhotoSelect.
  ///
  /// In fr, this message translates to:
  /// **'Photo {number} sur {total}'**
  String chatPhotoSelect(int number, int total);

  /// No description provided for @chatPhotoOpenFailed.
  ///
  /// In fr, this message translates to:
  /// **'Impossible d’ouvrir cette photo.'**
  String get chatPhotoOpenFailed;

  /// No description provided for @chatPhotoSaveFailed.
  ///
  /// In fr, this message translates to:
  /// **'Impossible de préparer la photo retouchée. Réessayez.'**
  String get chatPhotoSaveFailed;

  /// No description provided for @chatPhotoSendFailed.
  ///
  /// In fr, this message translates to:
  /// **'Impossible d’envoyer les photos. Réessayez.'**
  String get chatPhotoSendFailed;

  /// No description provided for @chatPhotoTooMany.
  ///
  /// In fr, this message translates to:
  /// **'Sélectionnez jusqu’à 10 photos.'**
  String get chatPhotoTooMany;

  /// No description provided for @chatPhotoPen.
  ///
  /// In fr, this message translates to:
  /// **'Dessin libre'**
  String get chatPhotoPen;

  /// No description provided for @chatPhotoLine.
  ///
  /// In fr, this message translates to:
  /// **'Ligne'**
  String get chatPhotoLine;

  /// No description provided for @chatPhotoRectangle.
  ///
  /// In fr, this message translates to:
  /// **'Rectangle'**
  String get chatPhotoRectangle;

  /// No description provided for @chatPhotoOval.
  ///
  /// In fr, this message translates to:
  /// **'Ovale'**
  String get chatPhotoOval;

  /// No description provided for @chatPhotoText.
  ///
  /// In fr, this message translates to:
  /// **'Texte'**
  String get chatPhotoText;

  /// No description provided for @chatPhotoTextHint.
  ///
  /// In fr, this message translates to:
  /// **'Saisir du texte'**
  String get chatPhotoTextHint;

  /// No description provided for @chatPhotoPlaceText.
  ///
  /// In fr, this message translates to:
  /// **'Placer le texte'**
  String get chatPhotoPlaceText;

  /// No description provided for @chatPhotoMoveText.
  ///
  /// In fr, this message translates to:
  /// **'Déplacer le texte'**
  String get chatPhotoMoveText;

  /// No description provided for @chatPhotoResizeText.
  ///
  /// In fr, this message translates to:
  /// **'Redimensionner le texte'**
  String get chatPhotoResizeText;

  /// No description provided for @chatPhotoThinStroke.
  ///
  /// In fr, this message translates to:
  /// **'Trait fin'**
  String get chatPhotoThinStroke;

  /// No description provided for @chatPhotoMediumStroke.
  ///
  /// In fr, this message translates to:
  /// **'Trait moyen'**
  String get chatPhotoMediumStroke;

  /// No description provided for @chatPhotoThickStroke.
  ///
  /// In fr, this message translates to:
  /// **'Trait épais'**
  String get chatPhotoThickStroke;

  /// No description provided for @chatPhotoWhite.
  ///
  /// In fr, this message translates to:
  /// **'Blanc'**
  String get chatPhotoWhite;

  /// No description provided for @chatPhotoBlack.
  ///
  /// In fr, this message translates to:
  /// **'Noir'**
  String get chatPhotoBlack;

  /// No description provided for @chatPhotoRed.
  ///
  /// In fr, this message translates to:
  /// **'Rouge'**
  String get chatPhotoRed;

  /// No description provided for @chatPhotoYellow.
  ///
  /// In fr, this message translates to:
  /// **'Jaune'**
  String get chatPhotoYellow;

  /// No description provided for @chatPhotoGreen.
  ///
  /// In fr, this message translates to:
  /// **'Vert'**
  String get chatPhotoGreen;

  /// No description provided for @chatPhotoBlue.
  ///
  /// In fr, this message translates to:
  /// **'Bleu'**
  String get chatPhotoBlue;

  /// No description provided for @reactionsNoRecent.
  ///
  /// In fr, this message translates to:
  /// **'Aucun emoji récent'**
  String get reactionsNoRecent;

  /// No description provided for @reactionsSearch.
  ///
  /// In fr, this message translates to:
  /// **'Rechercher un emoji'**
  String get reactionsSearch;

  /// No description provided for @mediaTitle.
  ///
  /// In fr, this message translates to:
  /// **'Tous les médias'**
  String get mediaTitle;

  /// No description provided for @mediaRecent.
  ///
  /// In fr, this message translates to:
  /// **'Récents'**
  String get mediaRecent;

  /// No description provided for @mediaLastWeek.
  ///
  /// In fr, this message translates to:
  /// **'La semaine dernière'**
  String get mediaLastWeek;

  /// No description provided for @mediaThisMonth.
  ///
  /// In fr, this message translates to:
  /// **'Ce mois-ci'**
  String get mediaThisMonth;

  /// No description provided for @mediaFilterAll.
  ///
  /// In fr, this message translates to:
  /// **'Médias'**
  String get mediaFilterAll;

  /// No description provided for @mediaFilterDocs.
  ///
  /// In fr, this message translates to:
  /// **'Docs'**
  String get mediaFilterDocs;

  /// No description provided for @mediaEmpty.
  ///
  /// In fr, this message translates to:
  /// **'Rien n’a encore été partagé dans cette discussion.'**
  String get mediaEmpty;

  /// No description provided for @mediaLoadOlder.
  ///
  /// In fr, this message translates to:
  /// **'Charger les plus anciens'**
  String get mediaLoadOlder;

  /// No description provided for @contactInfoTitle.
  ///
  /// In fr, this message translates to:
  /// **'Infos du contact'**
  String get contactInfoTitle;

  /// No description provided for @contactCall.
  ///
  /// In fr, this message translates to:
  /// **'Appel'**
  String get contactCall;

  /// No description provided for @chatPhotoDeleteText.
  ///
  /// In fr, this message translates to:
  /// **'Supprimer le texte'**
  String get chatPhotoDeleteText;

  /// No description provided for @avatarCardMessage.
  ///
  /// In fr, this message translates to:
  /// **'Envoyer un message'**
  String get avatarCardMessage;

  /// Spoken label of the bubble shown while the other side types.
  ///
  /// In fr, this message translates to:
  /// **'En train d’écrire…'**
  String get chatTypingLabel;

  /// No description provided for @settingsNotifications.
  ///
  /// In fr, this message translates to:
  /// **'Notifications'**
  String get settingsNotifications;

  /// No description provided for @settingsHelpCenter.
  ///
  /// In fr, this message translates to:
  /// **'Centre d’aide'**
  String get settingsHelpCenter;

  /// No description provided for @settingsReportProblem.
  ///
  /// In fr, this message translates to:
  /// **'Signaler un problème'**
  String get settingsReportProblem;

  /// No description provided for @settingsTerms.
  ///
  /// In fr, this message translates to:
  /// **'Conditions d’utilisation'**
  String get settingsTerms;

  /// No description provided for @settingsPrivacy.
  ///
  /// In fr, this message translates to:
  /// **'Politique de confidentialité'**
  String get settingsPrivacy;

  /// No description provided for @linkOpenFailed.
  ///
  /// In fr, this message translates to:
  /// **'Impossible d’ouvrir ce lien sur cet appareil.'**
  String get linkOpenFailed;

  /// No description provided for @forgotPasswordHelp.
  ///
  /// In fr, this message translates to:
  /// **'Pour réinitialiser votre mot de passe, adressez-vous à l’administrateur de votre équipe.'**
  String get forgotPasswordHelp;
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
