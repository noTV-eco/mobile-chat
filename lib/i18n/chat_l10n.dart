import 'dart:ui';

/// Bilingual German & English UI strings for noTV Chat.
/// Follows account language (`/api/language`) with device-locale fallback.
class ChatL10n {
  const ChatL10n(this.lang);

  final String lang;

  bool get isGerman => lang.toLowerCase().startsWith('de');

  Locale get locale => Locale(isGerman ? 'de' : 'en');

  static ChatL10n resolve({String? accountLang, Locale? deviceLocale}) {
    if (accountLang == 'de' || accountLang == 'en') {
      return ChatL10n(accountLang!);
    }
    final code =
        deviceLocale?.languageCode ??
        PlatformDispatcher.instance.locale.languageCode;
    return ChatL10n(code.toLowerCase().startsWith('de') ? 'de' : 'en');
  }

  static const Map<String, String> enStrings = {
    'app_title': 'noTV Chat',
    'sso_subtitle': 'Sign in with your noemt account (account.noemt.dev).',
    'email': 'Email',
    'password': 'Password',
    'totp_code': '2FA code',
    'totp_hint': 'Enter the 6-digit code from your authenticator app or a recovery code.',
    'sign_in': 'Sign in',
    'verify_2fa': 'Verify',
    'back': 'Back',
    'use_cookie': 'Sign in with a session cookie instead',
    'use_sso': 'Use email and password instead',
    'session_cookie': 'noemt_sso cookie',
    'session_cookie_hint':
        'Value of the noemt_sso cookie from a signed-in browser',
    'tg_connect_title': 'Connect Telegram',
    'tg_connect_subtitle': 'Sign in once with your Telegram account. The session stays on your own chat server.',
    'phone_number': 'Phone number (e.g. +49…)',
    'send_login_code': 'Send login code',
    'telegram_code': 'Telegram code',
    'tg_2fa_password': 'Telegram cloud password (2FA)',
    'sign_in_telegram': 'Sign in to Telegram',
    'change_phone': 'Change phone number',
    'sign_out_sso': 'Sign out of noemt',
    'err_network': 'Can’t reach the chat server. Check your connection.',
    'err_generic': 'Something went wrong. Please try again.',
    'err_missing_credentials': 'Enter your email and password.',
    'err_sign_in_failed': 'Sign-in failed.',
    'err_no_chat_session':
        'Signed in, but the chat server did not accept the session.',
    'err_2fa_failed': 'The verification code is not valid.',
    'err_2fa_expired': 'The verification step expired. Please sign in again.',
    'err_invalid_cookie': 'Invalid or expired session cookie.',
    'err_access_denied': 'This account has no access to noTV Chat.',
    'err_phone_required': 'Enter your phone number with country code.',
    'err_send_code': 'Could not send the login code.',
    'err_tg_sign_in': 'Telegram sign-in failed.',
    'err_tg_password_needed':
        'Your Telegram account has a cloud password. Enter it below.',
    'err_tg_not_configured': 'Telegram is not set up on the chat server yet.',
    'err_too_large': 'The file is too large to send.',
    'session_expired': 'Your session expired. Please sign in again.',
    'retry': 'Retry',
    'notifications_description': 'New chat messages',
    'microphone_denied': 'Allow microphone access to record a voice message.',
    'recording_voice': 'Recording voice message…',
    'e2ee_passphrase_info': 'Keys stay on your chat server. Share your passphrase outside Telegram.',
    'e2ee_set_key': 'Encryption settings',
    'e2ee_unlock': 'Add passphrase',
    'send_voice': 'Record voice message',
    'telegram_logout': 'Disconnect this device',
    'voice_call': 'Voice call',
    'search_chats': 'Search conversations…',
    'search_messages': 'Search messages in this chat…',
    'filter_all': 'All',
    'filter_dm': 'Direct',
    'filter_group': 'Groups',
    'filter_wa': 'WhatsApp',
    'filter_channel': 'Channels',
    'filter_archived': 'Archived',
    'reconnecting': 'Reconnecting to live updates…',
    'no_chats': 'No matching conversations.',
    'no_chats_yet': 'No conversations yet.',
    'chats_load_failed': 'Could not load conversations.',
    'messages_load_failed': 'Could not load messages.',
    'select_conversation': 'Select a conversation',
    'select_conversation_hint':
        'Choose a chat from the list to read and send messages.',
    'no_messages': 'No messages yet',
    'start_conversation_hint':
        'Send a message below to start the conversation.',
    'load_older': 'Load older messages',
    'loading_messages': 'Loading messages…',
    'jump_to_latest': 'Jump to latest',
    'direct_message': 'Direct message',
    'wa_bridge': 'WhatsApp via bridge',
    'group': 'Group',
    'channel': 'Channel',
    'forum': 'Forum',
    'topic': 'Topic',
    'members_count': 'members',
    'subscribers_count': 'subscribers',
    'is_typing': 'is typing…',
    'is_recording': 'is recording a voice message…',
    'you': 'You',
    'today': 'Today',
    'yesterday': 'Yesterday',
    'edited': 'edited',
    'forwarded_from': 'Forwarded from',
    'reply': 'Reply',
    'edit': 'Edit',
    'copy': 'Copy',
    'copied': 'Copied to clipboard',
    'delete': 'Delete',
    'delete_message_title': 'Delete message',
    'delete_message_confirm': 'This removes the message for everyone in the conversation where supported.',
    'cancel': 'Cancel',
    'save': 'Save',
    'close': 'Close',
    'pin': 'Pin',
    'unpin': 'Unpin',
    'archive': 'Archive',
    'unarchive': 'Unarchive',
    'rename': 'Rename',
    'rename_title': 'Rename conversation',
    'rename_hint': 'Custom name (leave empty to restore the original)',
    'mark_read': 'Mark as read',
    'room_details': 'Details',
    'search_in_chat': 'Search in conversation',
    'no_search_matches': 'No matching messages found.',
    'search_too_old': 'This message is too far back to show here.',
    'message_hint': 'Message…',
    'message_hint_e2ee': 'Encrypted message…',
    'replying_to': 'Replying to',
    'editing_message': 'Editing message',
    'attachment_ready': 'Attachment',
    'attach_file': 'Attach image or file',
    'stickers_emoji': 'Stickers & emoji',
    'send_message': 'Send message',
    'channel_readonly': 'Broadcast channel, read-only',
    'cannot_send': 'You can’t send messages in this conversation.',
    'photo': 'Photo',
    'video': 'Video',
    'round_video': 'Video message',
    'voice_message': 'Voice message',
    'sticker': 'Sticker',
    'gif': 'GIF',
    'file': 'File',
    'audio': 'Audio',
    'poll': 'Poll',
    'location': 'Location',
    'contact': 'Contact',
    'media': 'Media',
    'message': 'Message',
    'shared_photos': 'Shared photos',
    'conversation_id': 'Conversation ID',
    'members': 'Members',
    'no_members': 'Member list unavailable',
    'forum_topics': 'Topics',
    'all_topics': 'All topics',
    'voice_chat': 'Voice chat',
    'call_active': 'Voice chat active',
    'call_idle': 'No active voice chat',
    'call_start': 'Start voice chat',
    'call_join': 'Join',
    'call_leave': 'Leave',
    'call_end': 'End for everyone',
    'call_end_confirm': 'End the voice chat for everyone?',
    'call_mute': 'Mute',
    'call_unmute': 'Unmute',
    'call_participants': 'participants',
    'call_joined_elsewhere': 'You are in this voice chat from the browser.',
    'call_join_browser':
        'Joining with audio needs a browser: open chat.noemt.dev.',
    'call_not_supported': 'Voice chats are not available on this server.',
    'e2ee_title': 'End-to-end encryption',
    'e2ee_settings': 'Encryption settings',
    'e2ee_on': 'On, new messages are encrypted',
    'e2ee_on_no_key': 'On, waiting for the other side’s key',
    'e2ee_off': 'Off, messages are sent as plain text',
    'e2ee_unavailable': 'End-to-end encryption is not available in this chat.',
    'e2ee_dm_info': 'Keys stay on your chat server. Telegram only sees ciphertext. Files, voice messages and stickers are never encrypted.',
    'e2ee_room_info': 'Everyone who should read along needs the same passphrase. Share it outside Telegram. Files, voice messages and stickers are never encrypted.',
    'e2ee_turn_on': 'Turn on encryption',
    'e2ee_turn_off': 'Turn off encryption',
    'e2ee_turn_off_confirm': 'Turn off encryption? New messages are sent as plain text. Old messages stay readable.',
    'e2ee_share_key': 'Share my key again',
    'e2ee_your_key': 'Your key',
    'e2ee_their_key': 'Their key',
    'e2ee_new_key': 'New key',
    'e2ee_verified': 'Verified',
    'e2ee_not_verified': 'Not verified',
    'e2ee_mark_verified': 'Mark as verified',
    'e2ee_trust_new_key': 'Trust the new key',
    'e2ee_key_changed': 'This person announced a new key. Compare it with them before you trust it.',
    'e2ee_no_peer_key': 'No key from this person yet.',
    'e2ee_compare_hint': 'Compare both fingerprints with this person in person or on a call. If they match, mark the key as verified.',
    'e2ee_passphrase': 'Passphrase',
    'e2ee_passphrase_hint': 'At least 10 characters',
    'e2ee_passphrase_section':
        'Shared passphrase (also used by older app versions)',
    'e2ee_passphrase_short': 'The passphrase needs at least 10 characters.',
    'e2ee_use_passphrase': 'Encrypt with this passphrase',
    'e2ee_read_only': 'Only read old messages',
    'e2ee_saved_passphrases': 'Saved passphrases',
    'e2ee_locked': 'Encrypted with a passphrase or key you have not added',
    'e2ee_invalid': 'Message could not be decrypted',
    'e2ee_unverified': 'Encrypted, key not verified',
    'e2ee_encrypted': 'End-to-end encrypted',
    'e2ee_key_shared': 'Encryption key shared',
    'e2ee_key_exchanged': 'Encryption key exchanged',
    'e2ee_preview': 'Encrypted message',
    'e2ee_no_files': 'Files, voice messages and stickers are not end-to-end encrypted. Turn off encryption to send them.',
    'e2ee_state_changed': 'Encryption was switched on or off elsewhere. Check the setting and send again.',
    'e2ee_no_key_yet':
        'No encryption key yet. Waiting for the other side’s key.',
    'e2ee_too_long': 'Encrypted messages are limited to 2800 bytes.',
    'settings': 'Settings',
    'theme': 'Theme',
    'theme_system': 'System',
    'theme_light': 'Light',
    'theme_dark': 'Dark',
    'language': 'Language',
    'lang_auto': 'Automatic',
    'lang_en': 'English',
    'lang_de': 'Deutsch',
    'account': 'Account',
    'sign_out': 'Sign out',
    'sign_out_confirm': 'Sign out of noemt on this device?',
    'file_too_large': 'Files must be smaller than 10 MB.',
    'stickers_recent': 'Recent',
    'stickers_faved': 'Favourites',
    'emoji': 'Emoji',
    'sticker_packs': 'Sticker packs',
    'no_sticker_packs': 'No sticker packs installed.',
    'stickers_load_failed': 'Could not load stickers.',
    'voice_record': 'Record voice message',
    'voice_recording': 'Recording',
    'voice_send': 'Send voice message',
    'voice_pick_file': 'Send audio file',
    'voice_too_short': 'Too short. Tap the microphone and speak, then send.',
    'mic_permission_denied':
        'Microphone access is needed to record voice messages.',
    'audio_play_failed': 'Could not play this audio.',
    'refresh': 'Refresh',
    'admin': 'Admin',
    'owner': 'Owner',
    'bot': 'Bot',
    'notif_channel_name': 'Messages',
    'notif_channel_desc': 'Incoming Telegram and WhatsApp bridge messages',
    'play': 'Play',
    'pause': 'Pause',
    'undo': 'Undo',
    'clear_search': 'Clear search',
    'show_password': 'Show password',
    'hide_password': 'Hide password',
    'telegram_logout_confirm': 'Disconnect Telegram on this device? You can sign in again at any time.',
    'disconnect': 'Disconnect',
    'noemt_account': 'noemt account',
    'chat_archived': 'Conversation archived',
    'chat_unarchived': 'Conversation moved back to the inbox',
    'chat_pinned': 'Conversation pinned',
    'chat_unpinned': 'Conversation unpinned',
    'marked_read': 'Marked as read',
    'no_chats_hint': 'Try a different filter or search term.',
    'no_chats_yet_hint':
        'New conversations appear here as soon as messages arrive.',
    'archived_empty': 'No archived conversations.',
    'startup_failed': 'Could not start noTV Chat',
    'no_search_matches_hint': 'Try other words.',
    'remove_attachment': 'Remove',
    'scroll_to_message': 'Show message',
    'stop_recording': 'Stop',
    'message_actions': 'Message actions',
    'go_back': 'Back',
    'copy_id': 'Copy ID',
    'loading': 'Loading…',
    'chats_title': 'Chats',
    'section_pinned': 'Pinned',
    'section_all_chats': 'All chats',
    'unread_summary': '{n} unread',
    'all_caught_up': 'All caught up',
    'step_of': 'Step {n} of {total}',
    'show_all_chats': 'Show all chats',
    'appearance': 'Appearance',
    'live_call': 'Live',
    'members_online': '{n} online',
    'swipe_reply': 'Swipe to reply',
  };

  static const Map<String, String> deStrings = {
    'app_title': 'noTV Chat',
    'sso_subtitle': 'Melde dich mit deinem noemt-Konto an (account.noemt.dev).',
    'email': 'E-Mail',
    'password': 'Passwort',
    'totp_code': '2FA-Code',
    'totp_hint': 'Gib den 6-stelligen Code aus deiner Authenticator-App oder einen Wiederherstellungscode ein.',
    'sign_in': 'Anmelden',
    'verify_2fa': 'Bestätigen',
    'back': 'Zurück',
    'use_cookie': 'Stattdessen mit Sitzungs-Cookie anmelden',
    'use_sso': 'Stattdessen E-Mail und Passwort nutzen',
    'session_cookie': 'noemt_sso-Cookie',
    'session_cookie_hint':
        'Wert des noemt_sso-Cookies aus einem angemeldeten Browser',
    'tg_connect_title': 'Telegram verbinden',
    'tg_connect_subtitle': 'Melde dich einmal mit deinem Telegram-Konto an. Die Sitzung bleibt auf deinem eigenen Chat-Server.',
    'phone_number': 'Telefonnummer (z. B. +49 …)',
    'send_login_code': 'Anmeldecode senden',
    'telegram_code': 'Telegram-Code',
    'tg_2fa_password': 'Telegram-Cloud-Passwort (2FA)',
    'sign_in_telegram': 'Bei Telegram anmelden',
    'change_phone': 'Telefonnummer ändern',
    'sign_out_sso': 'Von noemt abmelden',
    'err_network': 'Chat-Server nicht erreichbar. Prüfe deine Verbindung.',
    'err_generic': 'Etwas ist schiefgelaufen. Bitte versuche es erneut.',
    'err_missing_credentials': 'Gib E-Mail und Passwort ein.',
    'err_sign_in_failed': 'Anmeldung fehlgeschlagen.',
    'err_no_chat_session':
        'Angemeldet, aber der Chat-Server hat die Sitzung nicht akzeptiert.',
    'err_2fa_failed': 'Der Bestätigungscode ist ungültig.',
    'err_2fa_expired':
        'Der Bestätigungsschritt ist abgelaufen. Bitte melde dich erneut an.',
    'err_invalid_cookie': 'Ungültiges oder abgelaufenes Sitzungs-Cookie.',
    'err_access_denied': 'Dieses Konto hat keinen Zugriff auf noTV Chat.',
    'err_phone_required': 'Gib deine Telefonnummer mit Ländervorwahl ein.',
    'err_send_code': 'Der Anmeldecode konnte nicht gesendet werden.',
    'err_tg_sign_in': 'Telegram-Anmeldung fehlgeschlagen.',
    'err_tg_password_needed':
        'Dein Telegram-Konto hat ein Cloud-Passwort. Gib es unten ein.',
    'err_tg_not_configured':
        'Telegram ist auf dem Chat-Server noch nicht eingerichtet.',
    'err_too_large': 'Die Datei ist zu groß zum Senden.',
    'session_expired':
        'Deine Sitzung ist abgelaufen. Bitte melde dich erneut an.',
    'retry': 'Erneut versuchen',
    'notifications_description': 'Neue Chat-Nachrichten',
    'microphone_denied':
        'Erlaube den Mikrofonzugriff, um eine Sprachnachricht aufzunehmen.',
    'recording_voice': 'Sprachnachricht wird aufgenommen…',
    'e2ee_passphrase_info': 'Schlüssel bleiben auf deinem Chat-Server. Teile die Passphrase außerhalb von Telegram.',
    'e2ee_set_key': 'Verschlüsselungseinstellungen',
    'e2ee_unlock': 'Passphrase hinzufügen',
    'send_voice': 'Sprachnachricht aufnehmen',
    'telegram_logout': 'Dieses Gerät abmelden',
    'voice_call': 'Sprachanruf',
    'search_chats': 'Unterhaltungen durchsuchen …',
    'search_messages': 'Nachrichten in diesem Chat suchen …',
    'filter_all': 'Alle',
    'filter_dm': 'Direkt',
    'filter_group': 'Gruppen',
    'filter_wa': 'WhatsApp',
    'filter_channel': 'Kanäle',
    'filter_archived': 'Archiviert',
    'reconnecting': 'Verbindung zu Live-Updates wird wiederhergestellt …',
    'no_chats': 'Keine passenden Unterhaltungen.',
    'no_chats_yet': 'Noch keine Unterhaltungen.',
    'chats_load_failed': 'Unterhaltungen konnten nicht geladen werden.',
    'messages_load_failed': 'Nachrichten konnten nicht geladen werden.',
    'select_conversation': 'Unterhaltung auswählen',
    'select_conversation_hint': 'Wähle einen Chat aus der Liste, um Nachrichten zu lesen und zu senden.',
    'no_messages': 'Noch keine Nachrichten',
    'start_conversation_hint':
        'Sende unten eine Nachricht, um die Unterhaltung zu beginnen.',
    'load_older': 'Ältere Nachrichten laden',
    'loading_messages': 'Nachrichten werden geladen …',
    'jump_to_latest': 'Zur neuesten Nachricht',
    'direct_message': 'Direktnachricht',
    'wa_bridge': 'WhatsApp über Bridge',
    'group': 'Gruppe',
    'channel': 'Kanal',
    'forum': 'Forum',
    'topic': 'Thema',
    'members_count': 'Mitglieder',
    'subscribers_count': 'Abonnenten',
    'is_typing': 'tippt …',
    'is_recording': 'nimmt eine Sprachnachricht auf …',
    'you': 'Du',
    'today': 'Heute',
    'yesterday': 'Gestern',
    'edited': 'bearbeitet',
    'forwarded_from': 'Weitergeleitet von',
    'reply': 'Antworten',
    'edit': 'Bearbeiten',
    'copy': 'Kopieren',
    'copied': 'In die Zwischenablage kopiert',
    'delete': 'Löschen',
    'delete_message_title': 'Nachricht löschen',
    'delete_message_confirm': 'Die Nachricht wird – sofern unterstützt – für alle in der Unterhaltung gelöscht.',
    'cancel': 'Abbrechen',
    'save': 'Speichern',
    'close': 'Schließen',
    'pin': 'Anpinnen',
    'unpin': 'Loslösen',
    'archive': 'Archivieren',
    'unarchive': 'Aus Archiv holen',
    'rename': 'Umbenennen',
    'rename_title': 'Unterhaltung umbenennen',
    'rename_hint':
        'Eigener Name (leer lassen, um den Originalnamen wiederherzustellen)',
    'mark_read': 'Als gelesen markieren',
    'room_details': 'Details',
    'search_in_chat': 'In Unterhaltung suchen',
    'no_search_matches': 'Keine passenden Nachrichten gefunden.',
    'search_too_old':
        'Diese Nachricht liegt zu weit zurück, um sie hier anzuzeigen.',
    'message_hint': 'Nachricht …',
    'message_hint_e2ee': 'Verschlüsselte Nachricht …',
    'replying_to': 'Antwort an',
    'editing_message': 'Nachricht wird bearbeitet',
    'attachment_ready': 'Anhang',
    'attach_file': 'Bild oder Datei anhängen',
    'stickers_emoji': 'Sticker & Emojis',
    'send_message': 'Nachricht senden',
    'channel_readonly': 'Broadcast-Kanal, nur lesen',
    'cannot_send': 'Du kannst in dieser Unterhaltung keine Nachrichten senden.',
    'photo': 'Foto',
    'video': 'Video',
    'round_video': 'Videonachricht',
    'voice_message': 'Sprachnachricht',
    'sticker': 'Sticker',
    'gif': 'GIF',
    'file': 'Datei',
    'audio': 'Audio',
    'poll': 'Umfrage',
    'location': 'Standort',
    'contact': 'Kontakt',
    'media': 'Medien',
    'message': 'Nachricht',
    'shared_photos': 'Geteilte Fotos',
    'conversation_id': 'Unterhaltungs-ID',
    'members': 'Mitglieder',
    'no_members': 'Mitgliederliste nicht verfügbar',
    'forum_topics': 'Themen',
    'all_topics': 'Alle Themen',
    'voice_chat': 'Sprachchat',
    'call_active': 'Sprachchat aktiv',
    'call_idle': 'Kein aktiver Sprachchat',
    'call_start': 'Sprachchat starten',
    'call_join': 'Beitreten',
    'call_leave': 'Verlassen',
    'call_end': 'Für alle beenden',
    'call_end_confirm': 'Sprachchat für alle beenden?',
    'call_mute': 'Stummschalten',
    'call_unmute': 'Stummschaltung aufheben',
    'call_participants': 'Teilnehmende',
    'call_joined_elsewhere': 'Du bist über den Browser in diesem Sprachchat.',
    'call_join_browser': 'Zum Beitreten mit Ton brauchst du einen Browser: öffne chat.noemt.dev.',
    'call_not_supported': 'Sprachchats sind auf diesem Server nicht verfügbar.',
    'e2ee_title': 'Ende-zu-Ende-Verschlüsselung',
    'e2ee_settings': 'Verschlüsselung',
    'e2ee_on': 'An, neue Nachrichten werden verschlüsselt',
    'e2ee_on_no_key': 'An, wartet auf den Schlüssel der Gegenseite',
    'e2ee_off': 'Aus, Nachrichten werden unverschlüsselt gesendet',
    'e2ee_unavailable':
        'Ende-zu-Ende-Verschlüsselung ist in diesem Chat nicht verfügbar.',
    'e2ee_dm_info': 'Die Schlüssel bleiben auf deinem Chat-Server. Telegram sieht nur Chiffretext. Dateien, Sprachnachrichten und Sticker werden nie verschlüsselt.',
    'e2ee_room_info': 'Alle, die mitlesen sollen, brauchen dieselbe Passphrase. Teile sie außerhalb von Telegram. Dateien, Sprachnachrichten und Sticker werden nie verschlüsselt.',
    'e2ee_turn_on': 'Verschlüsselung einschalten',
    'e2ee_turn_off': 'Verschlüsselung ausschalten',
    'e2ee_turn_off_confirm': 'Verschlüsselung ausschalten? Neue Nachrichten werden unverschlüsselt gesendet. Alte Nachrichten bleiben lesbar.',
    'e2ee_share_key': 'Meinen Schlüssel erneut teilen',
    'e2ee_your_key': 'Dein Schlüssel',
    'e2ee_their_key': 'Schlüssel der Gegenseite',
    'e2ee_new_key': 'Neuer Schlüssel',
    'e2ee_verified': 'Verifiziert',
    'e2ee_not_verified': 'Nicht verifiziert',
    'e2ee_mark_verified': 'Als verifiziert markieren',
    'e2ee_trust_new_key': 'Neuem Schlüssel vertrauen',
    'e2ee_key_changed': 'Diese Person hat einen neuen Schlüssel angekündigt. Vergleiche ihn mit ihr, bevor du ihm vertraust.',
    'e2ee_no_peer_key': 'Noch kein Schlüssel von dieser Person.',
    'e2ee_compare_hint': 'Vergleiche beide Fingerabdrücke persönlich oder am Telefon. Wenn sie übereinstimmen, markiere den Schlüssel als verifiziert.',
    'e2ee_passphrase': 'Passphrase',
    'e2ee_passphrase_hint': 'Mindestens 10 Zeichen',
    'e2ee_passphrase_section':
        'Gemeinsame Passphrase (auch von älteren App-Versionen genutzt)',
    'e2ee_passphrase_short': 'Die Passphrase braucht mindestens 10 Zeichen.',
    'e2ee_use_passphrase': 'Mit dieser Passphrase verschlüsseln',
    'e2ee_read_only': 'Nur alte Nachrichten lesen',
    'e2ee_saved_passphrases': 'Gespeicherte Passphrasen',
    'e2ee_locked':
        'Verschlüsselt mit einer Passphrase oder einem Schlüssel, der fehlt',
    'e2ee_invalid': 'Nachricht konnte nicht entschlüsselt werden',
    'e2ee_unverified': 'Verschlüsselt, Schlüssel nicht verifiziert',
    'e2ee_encrypted': 'Ende-zu-Ende-verschlüsselt',
    'e2ee_key_shared': 'Schlüssel geteilt',
    'e2ee_key_exchanged': 'Schlüssel ausgetauscht',
    'e2ee_preview': 'Verschlüsselte Nachricht',
    'e2ee_no_files': 'Dateien, Sprachnachrichten und Sticker werden nicht Ende-zu-Ende verschlüsselt. Schalte die Verschlüsselung aus, um sie zu senden.',
    'e2ee_state_changed': 'Die Verschlüsselung wurde anderswo ein- oder ausgeschaltet. Prüfe die Einstellung und sende erneut.',
    'e2ee_no_key_yet':
        'Noch kein Schlüssel. Warte auf den Schlüssel der Gegenseite.',
    'e2ee_too_long': 'Verschlüsselte Nachrichten sind auf 2800 Bytes begrenzt.',
    'settings': 'Einstellungen',
    'theme': 'Design',
    'theme_system': 'System',
    'theme_light': 'Hell',
    'theme_dark': 'Dunkel',
    'language': 'Sprache',
    'lang_auto': 'Automatisch',
    'lang_en': 'English',
    'lang_de': 'Deutsch',
    'account': 'Konto',
    'sign_out': 'Abmelden',
    'sign_out_confirm': 'Auf diesem Gerät von noemt abmelden?',
    'file_too_large': 'Dateien müssen kleiner als 10 MB sein.',
    'stickers_recent': 'Zuletzt',
    'stickers_faved': 'Favoriten',
    'emoji': 'Emojis',
    'sticker_packs': 'Stickerpakete',
    'no_sticker_packs': 'Keine Stickerpakete installiert.',
    'stickers_load_failed': 'Sticker konnten nicht geladen werden.',
    'voice_record': 'Sprachnachricht aufnehmen',
    'voice_recording': 'Aufnahme',
    'voice_send': 'Sprachnachricht senden',
    'voice_pick_file': 'Audiodatei senden',
    'voice_too_short':
        'Zu kurz. Tippe auf das Mikrofon, sprich und sende dann.',
    'mic_permission_denied':
        'Für Sprachnachrichten wird Zugriff auf das Mikrofon benötigt.',
    'audio_play_failed': 'Audio konnte nicht abgespielt werden.',
    'refresh': 'Aktualisieren',
    'admin': 'Admin',
    'owner': 'Inhaber',
    'bot': 'Bot',
    'notif_channel_name': 'Nachrichten',
    'notif_channel_desc':
        'Eingehende Telegram- und WhatsApp-Bridge-Nachrichten',
    'play': 'Abspielen',
    'pause': 'Pausieren',
    'undo': 'Rückgängig',
    'clear_search': 'Suche löschen',
    'show_password': 'Passwort anzeigen',
    'hide_password': 'Passwort verbergen',
    'telegram_logout_confirm': 'Telegram auf diesem Gerät trennen? Du kannst dich jederzeit wieder anmelden.',
    'disconnect': 'Trennen',
    'noemt_account': 'noemt-Konto',
    'chat_archived': 'Unterhaltung archiviert',
    'chat_unarchived': 'Unterhaltung zurück in den Posteingang verschoben',
    'chat_pinned': 'Unterhaltung angepinnt',
    'chat_unpinned': 'Unterhaltung losgelöst',
    'marked_read': 'Als gelesen markiert',
    'no_chats_hint': 'Probiere einen anderen Filter oder Suchbegriff.',
    'no_chats_yet_hint':
        'Neue Unterhaltungen erscheinen hier, sobald Nachrichten eintreffen.',
    'archived_empty': 'Keine archivierten Unterhaltungen.',
    'startup_failed': 'noTV Chat konnte nicht starten',
    'no_search_matches_hint': 'Probiere andere Wörter.',
    'remove_attachment': 'Entfernen',
    'scroll_to_message': 'Nachricht anzeigen',
    'stop_recording': 'Stopp',
    'message_actions': 'Nachrichtenaktionen',
    'go_back': 'Zurück',
    'copy_id': 'ID kopieren',
    'loading': 'Wird geladen …',
    'chats_title': 'Chats',
    'section_pinned': 'Angeheftet',
    'section_all_chats': 'Alle Chats',
    'unread_summary': '{n} ungelesen',
    'all_caught_up': 'Alles gelesen',
    'step_of': 'Schritt {n} von {total}',
    'show_all_chats': 'Alle Chats anzeigen',
    'appearance': 'Darstellung',
    'live_call': 'Live',
    'members_online': '{n} online',
    'swipe_reply': 'Zum Antworten wischen',
  };

  String t(String key) {
    final map = isGerman ? deStrings : enStrings;
    return map[key] ?? enStrings[key] ?? key;
  }

  String mediaLabel(String mediaType) {
    return switch (mediaType) {
      'photo' => t('photo'),
      'sticker' => t('sticker'),
      'gif' => t('gif'),
      'video' => t('video'),
      'round' => t('round_video'),
      'voice' => t('voice_message'),
      'audio' => t('audio'),
      'document' => t('file'),
      'poll' => t('poll'),
      'location' => t('location'),
      'contact' => t('contact'),
      _ => t('media'),
    };
  }

  /// Fixed English labels the chat server puts into previews (`mediaLabel`, `dialogPreview`,
  /// `replyPreviewOf`). Anything else (names, message text, service summaries) passes through.
  static const Map<String, String> _serverLabels = {
    'You': 'you',
    'Photo': 'photo',
    'Sticker': 'sticker',
    'GIF': 'gif',
    'Video': 'video',
    'Video message': 'round_video',
    'Voice message': 'voice_message',
    'Audio': 'audio',
    'File': 'file',
    'Poll': 'poll',
    'Location': 'location',
    'Contact': 'contact',
    'Media': 'media',
    'Message': 'message',
    'Encrypted message': 'e2ee_preview',
    'Encryption key shared': 'e2ee_key_shared',
  };

  String serverText(String text) {
    final trimmed = text.trim();
    if (trimmed.startsWith('🔒 ')) {
      final key = _serverLabels[trimmed.substring(3)];
      if (key != null) return '🔒 ${t(key)}';
    }
    final key = _serverLabels[trimmed];
    return key == null ? text : t(key);
  }

  /// `HH:mm` in both languages.
  String time(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  /// Full date: `07.12.2026` in German, `2026-12-07` in English.
  String date(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return isGerman ? '$d.$m.${dt.year}' : '${dt.year}-$m-$d';
  }

  /// Short date for the chat list: `07.12.` / `12/07`.
  String shortDate(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return isGerman ? '$d.$m.' : '$m/$d';
  }

  static const _weekdaysEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _weekdaysDe = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];

  /// Compact relative timestamp for the chat list: `14:05` today, `Yesterday`,
  /// a weekday within the last week, a short date this year, otherwise a full date.
  String relativeListTime(DateTime dt, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    final day = DateTime(dt.year, dt.month, dt.day);
    final diffDays = today.difference(day).inHours ~/ 24;
    if (diffDays <= 0) return time(dt);
    if (diffDays == 1) return t('yesterday');
    if (diffDays < 7) {
      return (isGerman ? _weekdaysDe : _weekdaysEn)[dt.weekday - 1];
    }
    if (dt.year == ref.year) return shortDate(dt);
    return date(dt);
  }

  /// Day separator label in a conversation: `Today`, `Yesterday` or a full date.
  String dayLabel(DateTime dt, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    final day = DateTime(dt.year, dt.month, dt.day);
    final diffDays = today.difference(day).inHours ~/ 24;
    if (diffDays == 0) return t('today');
    if (diffDays == 1) return t('yesterday');
    return date(dt);
  }

  /// `m:ss` duration for voice messages and the recorder.
  static String duration(Duration d) {
    final s = d.inSeconds < 0 ? 0 : d.inSeconds;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  /// Unread counter text, capped so badges stay small.
  static String unreadLabel(int count) => count > 99 ? '99+' : '$count';
}
