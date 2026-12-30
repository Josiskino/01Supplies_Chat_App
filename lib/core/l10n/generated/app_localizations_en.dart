// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => '01 Chat';

  @override
  String get appTagline => 'Internal logistics messaging';

  @override
  String get navConversations => 'Messages';

  @override
  String get navCalls => 'Calls';

  @override
  String get navContacts => 'Contacts';

  @override
  String get navSettings => 'Settings';

  @override
  String get conversationsTitle => 'Conversations';

  @override
  String get conversationsEmptyTitle => 'No conversations';

  @override
  String get conversationsEmptyMessage =>
      'Customer requests will show up here.';

  @override
  String get callsTitle => 'Calls';

  @override
  String get callsEmptyTitle => 'No calls';

  @override
  String get callsEmptyMessage => 'Your call history will show up here.';

  @override
  String get contactsTitle => 'Contacts';

  @override
  String get contactsEmptyTitle => 'No contacts';

  @override
  String get contactsEmptyMessage =>
      'Drivers, vendors and clients will show up here.';

  @override
  String get accountTitle => 'Settings';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get themeLabel => 'Theme';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get languageLabel => 'Language';

  @override
  String get languageFrench => 'French';

  @override
  String get languageEnglish => 'English';

  @override
  String get signIn => 'Sign in';

  @override
  String get signOut => 'Sign out';

  @override
  String get emailLabel => 'Email address';

  @override
  String get passwordLabel => 'Password';

  @override
  String get loginTitle => 'Sign in';

  @override
  String get loginSubtitle => 'Restricted to the 01Supplies logistics team';

  @override
  String get forgotPassword => 'Forgot password?';

  @override
  String get retry => 'Retry';

  @override
  String get cancel => 'Cancel';

  @override
  String get confirm => 'Confirm';

  @override
  String get search => 'Search';

  @override
  String get loading => 'Loading…';

  @override
  String get errorGeneric => 'Something went wrong.';

  @override
  String get errorNetwork =>
      'Can\'t connect. Check your network and try again.';

  @override
  String get refreshFailed => 'Couldn\'t refresh. Try again.';

  @override
  String unreadCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count unread messages',
      one: '1 unread message',
      zero: 'No unread messages',
    );
    return '$_temp0';
  }

  @override
  String get callsEmptyMessageAgent =>
      'Incoming calls and your callbacks will appear here.';

  @override
  String get callsMissedEmptyTitle => 'No missed calls';

  @override
  String get callsUnavailableTitle => 'Calls unavailable';

  @override
  String get callsUnavailableMessage => 'Support calls are not enabled.';

  @override
  String get callsFilterAll => 'All';

  @override
  String get callsFilterMissed => 'Missed';

  @override
  String get callsMicrophoneRequired =>
      'Allow the microphone to make and receive calls.';

  @override
  String get callsAllowMicrophone => 'Allow microphone';

  @override
  String get callsMicrophoneDialogTitle => 'Microphone access';

  @override
  String get callsMicrophoneDialogMessage =>
      '01 Chat only uses the microphone during calls. Allow access to answer and call back.';

  @override
  String get callsMicrophoneDialogContinue => 'Continue';

  @override
  String get availabilityLabel => 'Call status';

  @override
  String get availabilityAvailable => 'Available';

  @override
  String get availabilityPaused => 'Paused';

  @override
  String get availabilityBusy => 'In a call';

  @override
  String get availabilityOffline => 'Offline';

  @override
  String get availabilityAvailableHint => 'You receive customer calls.';

  @override
  String get availabilityPausedHint => 'You no longer receive calls.';

  @override
  String get availabilityBusyHint => 'New calls go to your colleagues.';

  @override
  String get availabilityOfflineHint => 'Call service unreachable.';

  @override
  String incomingCallsTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count incoming calls',
      one: 'Incoming call',
    );
    return '$_temp0';
  }

  @override
  String get incomingCallAccept => 'Answer';

  @override
  String get incomingCallDecline => 'Decline';

  @override
  String incomingCallWaiting(String duration) {
    return 'Waiting for $duration';
  }

  @override
  String waitingCustomers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count customers are waiting for the team',
      one: 'One customer is waiting for the team',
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
    return '$count d';
  }

  @override
  String waitingSemantics(String wait) {
    return 'Waiting for the team for $wait';
  }

  @override
  String get waitingAnswer => 'Reply';

  @override
  String callsWaitingQueue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count calls waiting',
      one: '1 call waiting',
    );
    return '$_temp0';
  }

  @override
  String callDurationSeconds(int seconds) {
    return '${seconds}s';
  }

  @override
  String callDurationMinutes(int minutes, int seconds) {
    return '${minutes}m ${seconds}s';
  }

  @override
  String get callRoleClient => 'Customer';

  @override
  String get callRoleDriver => 'Driver';

  @override
  String get callRoleVendor => 'Vendor';

  @override
  String get callStatusRinging => 'Ringing…';

  @override
  String get callStatusIncomingRinging => 'Incoming · ringing';

  @override
  String get callStatusInProgress => 'In progress';

  @override
  String get callStatusIncomingInProgress => 'Incoming · in progress';

  @override
  String get callStatusDeclined => 'Declined';

  @override
  String get callStatusCancelled => 'Cancelled';

  @override
  String get callStatusNoAnswer => 'No answer';

  @override
  String get callStatusMissed => 'Missed';

  @override
  String get callStatusAnswered => 'Answered';

  @override
  String get callStatusUnavailable => 'Support unavailable';

  @override
  String get callStatusEnded => 'Ended';

  @override
  String get callStatusIncomingEnded => 'Incoming · ended';

  @override
  String callOutgoing(String status) {
    return 'Outgoing · $status';
  }

  @override
  String callAnsweredBy(String name) {
    return 'Answered by $name';
  }

  @override
  String callStartedBy(String name) {
    return 'Started by $name';
  }

  @override
  String get callEndReasonEndedByYou => 'You hung up';

  @override
  String get callEndReasonEndedByPeer => 'The other party hung up';

  @override
  String get callEndReasonPeerLeft => 'Other party left';

  @override
  String get callEndReasonAudioFailed => 'Audio connection failed';

  @override
  String get callEndReasonNetwork => 'Network lost';

  @override
  String get callEndReasonTimeout => 'Nobody answered in time';

  @override
  String get callEndReasonNoAgent => 'No agent available';

  @override
  String get callEndReasonDeclined => 'Declined';

  @override
  String get callEndReasonCancelled => 'Caller hung up';

  @override
  String get callEndReasonServerRestart => 'Service restarted';

  @override
  String get callEndReasonOtherDevice => 'Taken on another device';

  @override
  String get callEndReasonRevoked => 'Access revoked';

  @override
  String get callEndReasonMicrophone => 'Microphone unavailable';

  @override
  String get callDirectionIncoming => 'Incoming';

  @override
  String get callDirectionOutgoing => 'Outgoing';

  @override
  String get callsYesterday => 'Yesterday';

  @override
  String get callsByYou => 'You';

  @override
  String get callCallback => 'Call back';

  @override
  String get callCallbackTooltip => 'Call';

  @override
  String get callOpenConversation => 'Open conversation';

  @override
  String get callMinimize => 'Minimize';

  @override
  String get callNoActive => 'No call in progress';

  @override
  String get callPlacing => 'Calling…';

  @override
  String get callIncomingAudio => 'Incoming audio call';

  @override
  String get callConnecting => 'Connecting audio…';

  @override
  String get callMute => 'Mute';

  @override
  String get callUnmute => 'Unmute';

  @override
  String get callSpeaker => 'Speaker';

  @override
  String get callEarpiece => 'Earpiece';

  @override
  String get callAudioBluetooth => 'Bluetooth';

  @override
  String get callAudioHeadset => 'Headset';

  @override
  String get callPeerMuted => 'Their microphone is off';

  @override
  String get callHangUp => 'Hang up';

  @override
  String get callHealthLocalPoor => 'Your connection is unstable';

  @override
  String get callHealthRemotePoor =>
      'The other party\'s connection is unstable';

  @override
  String get callHealthReconnecting => 'Reconnecting audio…';

  @override
  String get callSupportBrand => '01Supplies Support';

  @override
  String get callOpen => 'Open call';

  @override
  String get callErrorUnauthorized => 'Call session expired. Sign in again.';

  @override
  String get callErrorForbidden => 'This action is not allowed on this call.';

  @override
  String get callErrorUnavailable =>
      'The call service is unavailable right now.';

  @override
  String get callErrorBusy => 'You are already in a call.';

  @override
  String get callErrorAlreadyTaken => 'A colleague already took this call.';

  @override
  String get callErrorNotFound => 'This call no longer exists.';

  @override
  String get callErrorNotAccepted => 'The call has not been accepted yet.';

  @override
  String get callErrorNetwork =>
      'Can\'t reach the call service. Check your network.';

  @override
  String get callErrorAudio => 'The audio connection failed.';

  @override
  String get callErrorDisabled => 'Calls are temporarily disabled.';

  @override
  String get callErrorRateLimited => 'Too many attempts. Wait a few seconds.';

  @override
  String get callErrorOtherDevice => 'Call taken on another device';

  @override
  String get callErrorGeneric => 'The call failed.';

  @override
  String callNotificationTitle(String name) {
    return 'Incoming call · $name';
  }

  @override
  String get callRingtoneMute => 'Mute ringtone';

  @override
  String get callRingtoneUnmute => 'Unmute ringtone';

  @override
  String chatOrderNumber(String number) {
    return 'Order $number';
  }

  @override
  String inboxOrderNumber(String number) {
    return '($number)';
  }

  @override
  String get inboxTicketUnclaimed => 'Unassigned';

  @override
  String get inboxTicketMine => 'You';

  @override
  String get inboxTicketAssigned => 'Assigned';

  @override
  String inboxTicketAssignedTo(String name) {
    return 'Assigned to $name';
  }

  @override
  String get inboxEmpty => 'No conversations';

  @override
  String get supportCaseTitle => 'Support ticket';

  @override
  String get supportCaseAssigned => 'Assigned to';

  @override
  String get supportCaseOpen => 'Open';

  @override
  String get supportCaseInProgress => 'In progress';

  @override
  String get supportCaseResolved => 'Resolved';

  @override
  String get supportCaseClosed => 'Closed';

  @override
  String get supportCaseStatus => 'Status';

  @override
  String get supportCaseChange => 'Change status';

  @override
  String supportCaseChangeBody(String status) {
    return 'Change the status to “$status”? The customer will be notified.';
  }

  @override
  String get supportCaseChangeConfirm => 'Confirm';

  @override
  String get supportCaseAssign => 'Assign to a colleague';

  @override
  String get supportCaseAssignConfirm => 'Assign';

  @override
  String supportCaseAssignBody(String name) {
    return 'Assign this ticket to $name? They will be the sole assigned agent. The previous agent will be removed from the conversation.';
  }

  @override
  String get supportCaseNoAgent => 'No eligible colleagues';

  @override
  String get supportCaseSearch => 'Find a colleague';

  @override
  String get supportCaseBack => 'Back to ticket';

  @override
  String get supportCaseOrder => 'Linked order';

  @override
  String get supportCaseOrderDetails => 'View order';

  @override
  String get supportCaseTotal => 'Total';

  @override
  String get supportCaseOrderPending => 'Pending';

  @override
  String get supportCaseOrderConfirmed => 'Confirmed';

  @override
  String get supportCaseOrderPreparing => 'Preparing';

  @override
  String get supportCaseOrderReady => 'Ready';

  @override
  String get supportCaseOrderPickedUp => 'Picked up';

  @override
  String get supportCaseOrderTransit => 'In transit';

  @override
  String get supportCaseOrderDelivered => 'Delivered';

  @override
  String get supportCaseOrderCancelled => 'Cancelled';

  @override
  String get supportCaseUnavailable => 'Could not load this ticket.';

  @override
  String get supportCaseOrderUnavailable => 'Order details unavailable.';

  @override
  String get supportCaseDirectoryUnavailable =>
      'Could not load the team directory.';

  @override
  String get supportCaseSaveFailed =>
      'The change could not be saved. Refresh the ticket and try again.';

  @override
  String get supportCaseDenied =>
      'Your account does not have the required permissions.';

  @override
  String get supportCaseStale =>
      'This ticket has changed. Review the details and try again.';

  @override
  String get supportCaseRefresh => 'Refresh ticket';

  @override
  String get supportCaseClose => 'Dismiss ticket details';

  @override
  String get supportCaseAdmin => 'Administrator';

  @override
  String get supportCaseSupport => 'Support';

  @override
  String get supportCaseSuperAdmin => 'Super administrator';

  @override
  String get inboxToolsAll => 'All';

  @override
  String get inboxToolsUnread => 'Unread';

  @override
  String get inboxToolsUnclaimed => 'Unassigned';

  @override
  String get inboxToolsMine => 'Assigned to me';

  @override
  String get inboxToolsArchived => 'Archived';

  @override
  String get inboxToolsMuted => 'Muted';

  @override
  String get inboxToolsDrafts => 'Drafts';

  @override
  String get inboxToolsFilters => 'Filter conversations';

  @override
  String get inboxToolsArchive => 'Archive';

  @override
  String get inboxToolsUnarchive => 'Unarchive';

  @override
  String get inboxToolsMarkRead => 'Mark as read';

  @override
  String get inboxToolsMarkUnread => 'Mark as unread';

  @override
  String get inboxToolsMute => 'Mute notifications';

  @override
  String get inboxToolsUnmute => 'Unmute notifications';

  @override
  String get inboxToolsRemove => 'Remove from my list';

  @override
  String get inboxToolsRemoveTitle => 'Remove from my list?';

  @override
  String get inboxToolsRemoveBody =>
      'These conversations will be hidden on this device until the next message. Other participants will keep access to the messages.';

  @override
  String get inboxToolsConfirmRemove => 'Remove';

  @override
  String get inboxToolsSelect => 'Select';

  @override
  String get inboxToolsSelectAll => 'Select all';

  @override
  String get inboxToolsSelectNone => 'Deselect all';

  @override
  String inboxToolsSelection(int count) {
    return 'Selected ($count)';
  }

  @override
  String get inboxToolsActions => 'More actions';

  @override
  String get inboxToolsNoResults => 'No conversations found';

  @override
  String get inboxToolsClearFilters => 'Clear filters';

  @override
  String get inboxToolsDraft => 'Draft';

  @override
  String get inboxToolsTyping => 'typing…';

  @override
  String get inboxToolsSaveFailed =>
      'Could not save this change on this device.';

  @override
  String inboxToolsArchivedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count conversations archived',
      one: 'Conversation archived',
    );
    return '$_temp0';
  }

  @override
  String inboxToolsUnarchivedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count conversations unarchived',
      one: 'Conversation unarchived',
    );
    return '$_temp0';
  }

  @override
  String get inboxToolsUndo => 'Undo';

  @override
  String get inboxToolsReadFailed =>
      'Some conversations could not be marked as read. Try again.';

  @override
  String get inboxToolsSearch => 'Search all messages';

  @override
  String get inboxToolsUnavailable => 'Conversations unavailable';

  @override
  String get inboxPin => 'Pin';

  @override
  String get inboxUnpin => 'Unpin';

  @override
  String get inboxPinnedConversation => 'Pinned conversation';

  @override
  String get inboxPinnedSection => 'Pinned';

  @override
  String get inboxPinnedEmpty => 'No pinned conversations';

  @override
  String get threadToolsSearch => 'Search';

  @override
  String get threadToolsFind => 'Find in conversation';

  @override
  String get threadToolsDate => 'Find by date';

  @override
  String get threadToolsRecent =>
      'Messages saved on this device. Open a conversation to search further back.';

  @override
  String get threadToolsPrevious => 'Older';

  @override
  String get threadToolsNext => 'Newer';

  @override
  String get threadToolsOlder => 'Search older messages';

  @override
  String get threadToolsEmpty => 'No results';

  @override
  String get threadToolsMissing =>
      'Message not found in the available history.';

  @override
  String get threadToolsBottom => 'Go to latest message';

  @override
  String get threadToolsUnread => 'Unread messages';

  @override
  String get threadToolsHistoryError => 'History unavailable. Retry';

  @override
  String get threadToolsAll => 'All';

  @override
  String get threadToolsChats => 'Chats';

  @override
  String get threadToolsPhotos => 'Photos';

  @override
  String get threadToolsVideos => 'Videos';

  @override
  String get threadToolsLocations => 'Locations';

  @override
  String get threadToolsVoice => 'Voice messages';

  @override
  String get threadToolsDocuments => 'Documents';

  @override
  String get threadToolsLinks => 'Links';

  @override
  String get threadToolsFavorites => 'Starred';

  @override
  String get threadToolsStar => 'Star message';

  @override
  String get threadToolsUnstar => 'Unstar message';

  @override
  String get threadToolsPin => 'Pin for me';

  @override
  String get threadToolsUnpin => 'Unpin';

  @override
  String get threadToolsPinned => 'Pinned message';

  @override
  String get threadToolsInfo => 'Message info';

  @override
  String get threadToolsSent => 'Sent';

  @override
  String get threadToolsDelivered => 'Delivered';

  @override
  String get threadToolsRead => 'Read';

  @override
  String get threadToolsForwarded => 'Forwarded';

  @override
  String get threadToolsProfile => 'View contact';

  @override
  String get threadToolsMedia => 'Media, links and documents';

  @override
  String get threadToolsRefresh => 'Refresh conversation';

  @override
  String get threadToolsUnmute => 'Unmute notifications';

  @override
  String get threadToolsMute => 'Mute notifications';

  @override
  String get threadToolsSave => 'Save';

  @override
  String get threadToolsFailed => 'Could not complete the action. Try again.';

  @override
  String get threadToolsOrders => 'Related orders';

  @override
  String get threadToolsCopy => 'Copy';

  @override
  String get threadToolsCopied => 'Copied';

  @override
  String get threadToolsTicket => 'Manage ticket';

  @override
  String get threadToolsNote => 'Private note';

  @override
  String get threadToolsPrivate =>
      'Only on this device and for this account. Hidden from the customer and other agents.';

  @override
  String get threadToolsReminder => 'Set a reminder';

  @override
  String get threadToolsClearReminder => 'Cancel reminder';

  @override
  String get threadToolsReminderBody =>
      'A conversation needs your attention. Open 01 Chat.';

  @override
  String get threadToolsReminderSet => 'Reminder scheduled';

  @override
  String get threadToolsReminderError =>
      'Choose a future time and check notification permissions.';

  @override
  String get threadToolsLastPosition => 'Last position';

  @override
  String get threadToolsLive => 'Live location';

  @override
  String get threadToolsLiveConfirm =>
      'For 15 minutes, this message will update when you move. Sharing stops when you leave the conversation or put the app in the background. The last position will remain visible.';

  @override
  String get threadToolsStop => 'Stop';

  @override
  String get threadToolsLiveActive => 'Sharing live location';

  @override
  String get threadToolsLiveFailed =>
      'Sharing stopped. The last position you sent remains visible.';

  @override
  String get threadToolsReply => 'Reply';

  @override
  String get threadToolsEdit => 'Edit';

  @override
  String get threadToolsDelete => 'Delete';

  @override
  String get threadToolsMore => 'More options';

  @override
  String get threadToolsSaveFailed => 'Could not save on this device.';

  @override
  String get threadToolsAgent => 'Assigned agent';

  @override
  String get inboxChatUnavailable =>
      'Support and direct messages unavailable · Tap to retry';

  @override
  String get inboxWattisendOffline => 'Wattisend offline · Tap to retry';

  @override
  String get inboxSupportTab => 'Support';

  @override
  String get inboxDirectTab => 'Direct';

  @override
  String get inboxUnreadMessages => 'Unread messages';

  @override
  String get inboxSearchHint => 'Search conversations';

  @override
  String get inboxRoleClient => 'Customer';

  @override
  String get inboxRoleDelivery => 'Driver';

  @override
  String get inboxRoleVendor => 'Vendor';

  @override
  String get composeToolsReminderChannel => 'Follow-up reminders';

  @override
  String get composeToolsReminderShort => 'In 15 minutes';

  @override
  String get composeToolsReminderHour => 'In an hour';

  @override
  String get composeToolsReminderTomorrow => 'Tomorrow at 9 AM';

  @override
  String get composeToolsReminderCustom => 'Choose a date and time';

  @override
  String get composeToolsReminderCleared => 'Reminder cancelled';

  @override
  String get composeToolsReminderPermission =>
      'Allow 01 Chat notifications in your phone settings.';

  @override
  String get composeToolsReminderUnavailable =>
      'Reminders are available on Android and iOS.';

  @override
  String get composeToolsMenu => 'Emoji and formatting';

  @override
  String get composeToolsQuick => 'Quick replies';

  @override
  String get composeToolsBold => 'Bold';

  @override
  String get composeToolsItalic => 'Italic';

  @override
  String get composeToolsStrike => 'Strikethrough';

  @override
  String get composeToolsHelloKey => '/hello';

  @override
  String get composeToolsHello => 'Hello, how can I help you?';

  @override
  String get composeToolsOrderKey => '/order';

  @override
  String get composeToolsOrder => 'Could you please send me your order number?';

  @override
  String get composeToolsAddressKey => '/address';

  @override
  String get composeToolsAddress =>
      'Could you confirm your address and share a nearby landmark for the delivery?';

  @override
  String get composeToolsDelayKey => '/delay';

  @override
  String get composeToolsDelay =>
      'Sorry for the wait. I’ll check on your order and get back to you.';

  @override
  String get composeToolsThanksKey => '/thanks';

  @override
  String get composeToolsThanks =>
      'Thank you for letting us know. Have a great day!';

  @override
  String get composeToolsContact => 'Contact';

  @override
  String get composeToolsNoContact => 'No contact to send';

  @override
  String get contactCardTitle => 'Send a contact';

  @override
  String get contactCardChooseNumber => 'Choose the number to send';

  @override
  String get contactCardMessage => 'Message';

  @override
  String get contactCardCall => 'Call';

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
    return 'Send ($count)';
  }

  @override
  String contactCardRemove(String name) {
    return 'Remove $name';
  }

  @override
  String contactCardNumbers(int count) {
    return '$count numbers';
  }

  @override
  String get composeToolsLive => 'Live location';

  @override
  String get composeToolsScan => 'Scan to PDF';

  @override
  String get composeToolsScanFailed =>
      'Could not create the PDF. Take another photo.';

  @override
  String get composeToolsScanning => 'Creating PDF…';

  @override
  String get composeToolsPreview => 'Preview';

  @override
  String get composeToolsPhotoQuality => 'Photo quality';

  @override
  String get composeToolsOriginal => 'High quality';

  @override
  String get composeToolsStandard => 'Data saver';

  @override
  String get composeToolsOriginalDescription =>
      'Original photos or high-resolution edits';

  @override
  String get composeToolsStandardDescription =>
      'Resize large photos to 1,280 px';

  @override
  String get composeToolsCaption => 'Add a caption';

  @override
  String get composeToolsComment => 'Add a comment';

  @override
  String get composeToolsAddComment =>
      'Add a comment to the forwarded messages';

  @override
  String get chatAttachTitle => 'Attach';

  @override
  String get chatAttachPhotoLibrary => 'Photo library';

  @override
  String get chatAttachCamera => 'Take a photo';

  @override
  String get chatMessageDeleted => 'Message deleted';

  @override
  String get chatMessageEdited => 'Edited';

  @override
  String get callTraceVoice => 'Voice call';

  @override
  String get callTraceMissed => 'Missed voice call';

  @override
  String get callTraceCallBack => 'Tap to call back';

  @override
  String get chatAttachDocument => 'Document';

  @override
  String get chatAttachVideo => 'Video';

  @override
  String get chatVideoOpenAction => 'Play video';

  @override
  String get chatVideoUnsupported =>
      'Choose an MP4, MOV, MPEG, AVI, WebM or MKV video.';

  @override
  String get chatShowMore => 'Show more';

  @override
  String get chatShowLess => 'Show less';

  @override
  String get chatGoogleMaps => 'Google Maps';

  @override
  String get chatPhoneWhatsApp => 'WhatsApp';

  @override
  String get chatPhoneDialer => 'Phone';

  @override
  String get chatLinkOpenFailed => 'Could not open this link.';

  @override
  String get chatAttachChooseImages => 'Choose images';

  @override
  String get chatAttachChooseDocument => 'Choose a document';

  @override
  String get chatDocumentTypeGroup => 'Documents';

  @override
  String get chatDocumentSave => 'Save a copy…';

  @override
  String get chatDocumentOpenAction => 'Open document';

  @override
  String chatDocumentDownloading(int percent) {
    return 'Downloading… $percent%';
  }

  @override
  String chatDocumentUploading(int percent) {
    return 'Uploading… $percent%';
  }

  @override
  String get chatDocumentUnavailable => 'File unavailable';

  @override
  String get chatDocumentRetry => 'Retry';

  @override
  String get chatDocumentDownloadFailed =>
      'Download failed. Check your connection and try again.';

  @override
  String get chatDocumentExpired => 'The file link has expired. Try again.';

  @override
  String get chatDocumentNoViewer =>
      'No app on this device can open this file.';

  @override
  String get chatDocumentStorageFailed =>
      'The file could not be saved on this device.';

  @override
  String get chatDocumentSaved => 'Copy saved.';

  @override
  String get chatMediaSavedToGallery => 'Saved to your photos.';

  @override
  String get chatGalleryDenied =>
      'Allow 01 Chat to add to your photos in Settings, then try again.';

  @override
  String get chatImageSave => 'Download image';

  @override
  String get chatImageRetry => 'Download';

  @override
  String get settingsAutoSavePhotos => 'Save received photos';

  @override
  String get settingsDiscussionSounds => 'Discussion sounds';

  @override
  String profilePhotoViewLabel(String name) {
    return 'View $name\'s profile photo';
  }

  @override
  String get profilePhotoUnavailable => 'Photo unavailable';

  @override
  String get profilePhotoRoleDriver => 'Driver';

  @override
  String get profilePhotoRoleClient => 'Customer';

  @override
  String get profilePhotoRoleSupport => 'Support';

  @override
  String get profilePhotoRoleVendor => 'Vendor';

  @override
  String chatDocumentTooLarge(int max) {
    return 'This file is larger than $max MB, the maximum allowed size.';
  }

  @override
  String get chatDocumentEmpty => 'This file is empty.';

  @override
  String get chatDocumentUnsupported =>
      'Unsupported format. Accepted formats: PDF, Word, Excel, PowerPoint, TXT and CSV.';

  @override
  String get chatDocumentSendFailed =>
      'The document could not be sent. Try again.';

  @override
  String get chatDocumentPickFailed => 'Files cannot be accessed.';

  @override
  String get chatFileSizeBytes => 'B';

  @override
  String get chatFileSizeKb => 'KB';

  @override
  String get chatFileSizeMb => 'MB';

  @override
  String get voiceToolsRecord => 'Record a voice note';

  @override
  String get voiceToolsDiscard => 'Discard recording';

  @override
  String get voiceToolsStopped => 'Recording interrupted. Try again.';

  @override
  String get voiceToolsFailed => 'Can’t record a voice note. Try again.';

  @override
  String get voiceToolsPermission =>
      'Allow microphone access to record a voice note.';

  @override
  String get voiceToolsTooShort =>
      'Note too short. Record for at least one second.';

  @override
  String get voiceToolsSlideCancel => 'Slide to cancel';

  @override
  String get voiceToolsLock => 'Lock';

  @override
  String get voiceToolsPause => 'Pause recording';

  @override
  String get voiceToolsResume => 'Resume recording';

  @override
  String get voiceToolsReview => 'Finish and listen';

  @override
  String get voiceToolsSend => 'Send voice note';

  @override
  String get voiceToolsSpeed => 'Playback speed';

  @override
  String get voiceToolsSpeedOneHalf => '1.5×';

  @override
  String get voiceToolsSpeedNormal => '1×';

  @override
  String get voiceToolsSpeedDouble => '2×';

  @override
  String get voiceToolsNote => 'Voice note';

  @override
  String get voiceToolsStop => 'Close player';

  @override
  String get voiceToolsUnavailable => 'Audio unavailable';

  @override
  String get voiceToolsRetry => 'Retry playback';

  @override
  String get voiceToolsPauseAudio => 'Pause playback';

  @override
  String get voiceToolsPlayAudio => 'Play voice note';

  @override
  String get voiceToolsTranscribe => 'Transcribe';

  @override
  String get voiceToolsHide => 'Hide';

  @override
  String get voiceToolsShow => 'Show transcript';

  @override
  String get voiceToolsWorking => 'Transcribing on this device…';

  @override
  String get voiceToolsTranscriptFailed =>
      'Transcription unavailable on this device.';

  @override
  String get voiceToolsTranscriptLabel => 'Automatic transcript';

  @override
  String get voiceToolsModelTitle => 'Enable offline transcription?';

  @override
  String get voiceToolsModelNotice =>
      'Download the English Vosk model from alphacephei.com (42 MB, about 71 MB installed)? Your voice notes stay on this device. Automatic transcripts can contain errors.';

  @override
  String get voiceToolsModelDownload => 'Download';

  @override
  String get voiceToolsModelWorking => 'Downloading speech model…';

  @override
  String get voiceToolsModelFailed =>
      'Download failed. Check your network connection and available storage.';

  @override
  String get voiceNotePosition => 'Voice note position';

  @override
  String get chatLocationTitle => 'Location';

  @override
  String get chatLocationSharedTitle => 'Shared location';

  @override
  String get chatLocationLatitude => 'Latitude';

  @override
  String get chatLocationLongitude => 'Longitude';

  @override
  String get chatLocationCopy => 'Copy';

  @override
  String get chatLocationCopied => 'Copied';

  @override
  String get chatLocationCopyCoordinates => 'Copy coordinates';

  @override
  String get chatLocationOpenInMaps => 'Open in Maps';

  @override
  String get chatLocationOpenFailed => 'No map app could be opened';

  @override
  String get chatLocationMoreActions => 'More actions';

  @override
  String get chatShareLocation => 'Send my location';

  @override
  String get chatShareLocationHint => 'Share your current location';

  @override
  String get chatLocationLocating => 'Getting your location…';

  @override
  String get chatLocationConfirmTitle => 'Send your location?';

  @override
  String chatLocationConfirmBody(int meters) {
    return 'Your current location (accuracy ±$meters m) will be shared in this conversation.';
  }

  @override
  String get chatLocationSend => 'Send';

  @override
  String get chatLocationPermissionDenied =>
      'Allow location access to share it.';

  @override
  String get chatLocationPermissionDeniedForever =>
      'Location access is blocked. Enable it in settings.';

  @override
  String get chatLocationServiceDisabled =>
      'Location services are off. Turn them on to share your location.';

  @override
  String get chatLocationUnavailable =>
      'Couldn\'t get your location. Try again.';

  @override
  String get chatLocationPreview => '📍 Position';

  @override
  String get chatLocationOpenSettings => 'Settings';

  @override
  String get contactsSearchHint => 'Name, phone or store';

  @override
  String get contactsFilterAll => 'All';

  @override
  String get contactsFilterDrivers => 'Drivers';

  @override
  String get contactsFilterVendors => 'Partners';

  @override
  String get contactsFilterClients => 'Clients';

  @override
  String get contactsKindDriver => 'Driver';

  @override
  String get contactsKindVendor => 'Partner';

  @override
  String get contactsKindClient => 'Client';

  @override
  String get contactsKindWattisend => 'Wattisend';

  @override
  String get contactsNoResultTitle => 'No contact found';

  @override
  String get contactsNoResultMessage => 'Try a name, a number or a store.';

  @override
  String get contactsUnavailableTitle => 'List unavailable';

  @override
  String get contactsUnavailableMessage =>
      'This list could not be loaded. Pull down to retry.';

  @override
  String contactsPartialNotice(String sources) {
    return 'Currently unavailable: $sources';
  }

  @override
  String get contactsNoAccount => 'This contact has no reachable account.';

  @override
  String get chatForwardSelect => 'Select';

  @override
  String get chatForward => 'Forward';

  @override
  String chatForwardCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count messages selected',
      one: '1 message selected',
    );
    return '$_temp0';
  }

  @override
  String chatForwardToMany(int count) {
    return 'Forward to $count recipients';
  }

  @override
  String chatForwardPartial(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delivery incomplete for $count recipients.',
      one: 'Delivery incomplete for 1 recipient.',
    );
    return '$_temp0';
  }

  @override
  String get chatForwardTitle => 'Forward to…';

  @override
  String get chatForwardSearch => 'Name, phone or order';

  @override
  String get chatForwardEmpty => 'No recipients found';

  @override
  String chatForwardStarted(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Forwarding to $count recipients…',
      one: 'Forwarding…',
    );
    return '$_temp0';
  }

  @override
  String get chatForwardIncomplete =>
      'Some forwarded messages were not sent. Open the conversation to try again.';

  @override
  String get chatForwardLost =>
      'The messages could not be forwarded. Check your connection, then forward them again.';

  @override
  String get chatForwardFailed =>
      'Forwarding stopped. Retry to send the remaining messages.';

  @override
  String get chatPhotoPreview => 'Photo preview';

  @override
  String get chatPhotoEdit => 'Edit photo';

  @override
  String get chatPhotoApply => 'Apply edits';

  @override
  String get chatPhotoUndo => 'Undo';

  @override
  String get chatPhotoSend => 'Send';

  @override
  String chatPhotoSelect(int number, int total) {
    return 'Photo $number of $total';
  }

  @override
  String get chatPhotoOpenFailed => 'This photo could not be opened.';

  @override
  String get chatPhotoSaveFailed =>
      'The edited photo could not be prepared. Try again.';

  @override
  String get chatPhotoSendFailed => 'Photos could not be sent. Try again.';

  @override
  String get chatPhotoTooMany => 'Select up to 10 photos.';

  @override
  String get chatPhotoPen => 'Freehand';

  @override
  String get chatPhotoLine => 'Line';

  @override
  String get chatPhotoRectangle => 'Rectangle';

  @override
  String get chatPhotoOval => 'Oval';

  @override
  String get chatPhotoText => 'Text';

  @override
  String get chatPhotoTextHint => 'Enter text';

  @override
  String get chatPhotoPlaceText => 'Place text';

  @override
  String get chatPhotoMoveText => 'Move text';

  @override
  String get chatPhotoResizeText => 'Resize text';

  @override
  String get chatPhotoThinStroke => 'Thin stroke';

  @override
  String get chatPhotoMediumStroke => 'Medium stroke';

  @override
  String get chatPhotoThickStroke => 'Thick stroke';

  @override
  String get chatPhotoWhite => 'White';

  @override
  String get chatPhotoBlack => 'Black';

  @override
  String get chatPhotoRed => 'Red';

  @override
  String get chatPhotoYellow => 'Yellow';

  @override
  String get chatPhotoGreen => 'Green';

  @override
  String get chatPhotoBlue => 'Blue';

  @override
  String get reactionsNoRecent => 'No recent emoji';

  @override
  String get reactionsSearch => 'Search emoji';

  @override
  String get mediaTitle => 'All media';

  @override
  String get mediaRecent => 'Recent';

  @override
  String get mediaLastWeek => 'Last week';

  @override
  String get mediaThisMonth => 'This month';

  @override
  String get mediaFilterAll => 'Media';

  @override
  String get mediaFilterDocs => 'Docs';

  @override
  String get mediaEmpty => 'Nothing has been shared in this conversation yet.';

  @override
  String get mediaLoadOlder => 'Load older';

  @override
  String get contactInfoTitle => 'Contact info';

  @override
  String get contactCall => 'Call';

  @override
  String get chatPhotoDeleteText => 'Delete text';

  @override
  String get avatarCardMessage => 'Send a message';

  @override
  String get chatTypingLabel => 'Typing…';

  @override
  String get settingsNotifications => 'Notifications';

  @override
  String get settingsHelpCenter => 'Help center';

  @override
  String get settingsReportProblem => 'Report a problem';

  @override
  String get settingsTerms => 'Terms of use';

  @override
  String get settingsPrivacy => 'Privacy policy';

  @override
  String get linkOpenFailed => 'This link cannot be opened on this device.';

  @override
  String get forgotPasswordHelp =>
      'To reset your password, contact your team administrator.';
}
