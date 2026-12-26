import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../models/chat_message.dart';
import '../models/crop_diagnosis.dart';
import '../models/crop_photo.dart';
import '../models/product.dart';
import '../services/ai_failure.dart';
import '../services/ask_cassia_service.dart';
import '../services/crop_doctor_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_palette.dart';
import '../widgets/cassia_ui.dart';
import '../widgets/diagnosis_card.dart';
import '../widgets/language_toggle.dart';
import 'account/farmer_auth_screen.dart';

/// The AI Assistant — Crop Doctor and Ask Cassia combined into one chat.
///
/// A farmer types a farming question, or attaches up to three crop photos
/// (with an optional note) to get a diagnosis — both go through the same
/// thread, so a diagnosis's follow-up question is just the next message.
/// Requires a signed-in farmer or dealer account; signed out, the farmer is
/// offered the sign-in screen instead.
///
/// Diagnoses call `diagnoseCrop`, chat calls `askCassia` — both Cloud
/// Functions (the OpenAI key stays server-side). Answers come in the app's
/// current language.
class AiAssistantScreen extends StatefulWidget {
  const AiAssistantScreen({
    super.key,
    this.product,
    this.chatService,
    this.cropService,
    this.auth,
    this.embedded = false,
    this.initialQuestion,
  });

  final Product? product;

  /// Replaceable in tests; defaults to `FirebaseAuth.instance`.
  final FirebaseAuth? auth;

  /// True when shown as a tab under the app's shared header: the screen then
  /// has no bar of its own and shows its name as a page title instead.
  final bool embedded;

  /// A question to ask straight away, as when the chat is opened from one of
  /// Home's "Common Problems".
  final String? initialQuestion;

  /// Replaceable in tests; defaults to the real Cloud Function client.
  final AskCassiaService? chatService;

  /// Replaceable in tests; defaults to the real Cloud Function client.
  final CropDoctorService? cropService;

  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

/// One entry in the chat thread.
class _Entry {
  const _Entry(this.message, {this.diagnosis, this.photos = const []});

  /// Also what is sent to `askCassia` as conversation history — a diagnosis
  /// entry's text is its full plain-text summary, so a follow-up question
  /// still has it for context.
  final ChatMessage message;

  /// Set when this is Cassia's reply to a diagnosis request: shown as cards
  /// instead of plain text.
  final CropDiagnosis? diagnosis;

  /// Set when this is the farmer's own message with photos attached: shown
  /// as thumbnails above any text they typed.
  final List<CropPhoto> photos;
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  late final AskCassiaService _chatService =
      widget.chatService ?? AskCassiaService();
  late final CropDoctorService _cropService =
      widget.cropService ?? CropDoctorService();
  late final FirebaseAuth _auth = widget.auth ?? FirebaseAuth.instance;

  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<_Entry> _entries = [];
  final List<CropPhoto> _staged = [];

  bool _sending = false;
  AiFailure? _failure;

  /// The photos and note of the diagnosis that just failed, so "Try again"
  /// can send them again. Null when it was a chat reply that failed.
  ({List<CropPhoto> photos, String note})? _failedDiagnosis;

  AppPalette get _c => context.colors;
  AppStrings get _s => context.s;

  static const _solidGreen = AppColors.greenLight;
  static const int _maxPhotos = CropDoctorService.maxPhotos;

  @override
  void initState() {
    super.initState();
    final first = widget.initialQuestion;
    if (first != null) {
      // After the first frame, so the language is known when it is sent.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _sendText(first);
      });
    }
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------- sending

  /// Sends a question straight away (a suggestion or the initial question).
  Future<void> _sendText(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _sending) return;
    setState(() => _entries.add(_Entry(ChatMessage.user(trimmed))));
    await _requestReply();
  }

  /// Sends whatever is typed and/or staged in the input bar.
  Future<void> _sendFromInput() async {
    if (_sending) return;
    final text = _input.text.trim();
    final photos = List<CropPhoto>.of(_staged);
    if (text.isEmpty && photos.isEmpty) return;
    _input.clear();
    setState(() {
      _staged.clear();
      _entries.add(_Entry(ChatMessage.user(text), photos: photos));
    });
    if (photos.isNotEmpty) {
      await _requestDiagnosis(photos, note: text);
    } else {
      await _requestReply();
    }
  }

  /// Repeats whichever request just failed.
  Future<void> _retry() {
    final failed = _failedDiagnosis;
    return failed == null
        ? _requestReply()
        : _requestDiagnosis(failed.photos, note: failed.note);
  }

  /// Asks for a reply to the conversation so far.
  Future<void> _requestReply() async {
    setState(() {
      _sending = true;
      _failure = null;
      _failedDiagnosis = null;
    });
    _scrollToEnd();
    try {
      final reply = await _chatService.ask(
        [for (final e in _entries) e.message],
        language: _s.languageCode,
        product: widget.product,
      );
      if (!mounted) return;
      setState(() {
        _entries.add(_Entry(ChatMessage.assistant(reply)));
        _sending = false;
      });
    } on AiFailure catch (e) {
      _fail(e);
    } catch (_) {
      _fail(const AiFailure(AiFailureKind.other));
    }
    _scrollToEnd();
  }

  Future<void> _requestDiagnosis(List<CropPhoto> photos, {required String note}) async {
    final s = _s;
    setState(() {
      _sending = true;
      _failure = null;
      _failedDiagnosis = null;
    });
    _scrollToEnd();

    CropDiagnosis? diagnosis;
    AiFailure? failure;
    try {
      diagnosis = await _cropService.diagnose(
        photos,
        language: s.languageCode,
        notes: note,
      );
    } on AiFailure catch (e) {
      failure = e;
    } catch (_) {
      failure = const AiFailure(AiFailureKind.other);
    }
    if (!mounted) return;

    final result = diagnosis;
    setState(() {
      _sending = false;
      _failure = failure;
      if (failure != null) _failedDiagnosis = (photos: photos, note: note);
      if (result != null) {
        _entries.add(_Entry(
          ChatMessage.assistant(diagnosisPlainText(result, s)),
          diagnosis: result,
        ));
      }
    });
    _scrollToEnd();
  }

  void _fail(AiFailure failure) {
    if (!mounted) return;
    setState(() {
      _failure = failure;
      _sending = false;
    });
  }

  void _newChat() {
    setState(() {
      _entries.clear();
      _staged.clear();
      _failure = null;
      _failedDiagnosis = null;
    });
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  // -------------------------------------------------------------- photos

  Future<void> _attach() async {
    if (_staged.length >= _maxPhotos) {
      _toast(_s.photoLimit(_maxPhotos));
      return;
    }
    final source = await _pickSource();
    if (source == null || !mounted) return;
    FocusScope.of(context).unfocus();
    try {
      if (source == ImageSource.camera) {
        final file = await _cropService.pickImage(ImageSource.camera);
        if (file == null) return;
        final photo = await CropPhoto.fromFile(file);
        if (!mounted) return;
        setState(() => _staged.add(photo));
      } else {
        final files =
            await _cropService.pickFromGallery(_maxPhotos - _staged.length);
        if (files.isEmpty) return;
        final photos = [for (final f in files) await CropPhoto.fromFile(f)];
        if (!mounted) return;
        setState(
            () => _staged.addAll(photos.take(_maxPhotos - _staged.length)));
      }
    } catch (_) {
      if (mounted) _toast(_s.couldNotAddPhoto);
    }
  }

  Future<ImageSource?> _pickSource() {
    return showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: _c.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Text('📷', style: TextStyle(fontSize: 20)),
              title: Text(_s.takePhoto),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Text('🖼️', style: TextStyle(fontSize: 20)),
              title: Text(_s.chooseFromGallery),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
  }

  /// The design's toast: a dark pill that comes and goes by itself.
  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontSize: 14),
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.ink,
        shape: const StadiumBorder(),
        duration: const Duration(milliseconds: 2400),
      ));
  }

  // ---------------------------------------------------------------- page

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      initialData: _auth.currentUser,
      stream: _auth.authStateChanges(),
      builder: (context, snapshot) {
        final signedIn = snapshot.data != null;
        final about = widget.product;
        final newChat = _entries.isEmpty
            ? null
            : IconButton(
                onPressed: _sending ? null : _newChat,
                icon: const Icon(Icons.add_comment_outlined),
                tooltip: _s.newChat,
                color: widget.embedded ? _c.green : null,
                padding: widget.embedded ? EdgeInsets.zero : null,
                constraints: widget.embedded
                    ? const BoxConstraints.tightFor(width: 40, height: 40)
                    : null,
              );

        return Scaffold(
          appBar: widget.embedded
              ? null
              : AppBar(
                  title: Text(_s.navAiAssistant),
                  actions: [
                    if (signedIn) ?newChat,
                    const LanguageToggle(),
                    const SizedBox(width: 4),
                  ],
                ),
          body: !signedIn
              ? _signInGate()
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (about != null) _productBanner(about),
                    Expanded(child: _page(about, newChat)),
                    _inputBar(),
                  ],
                ),
        );
      },
    );
  }

  /// Shown instead of the chat when no farmer/dealer account is signed in.
  Widget _signInGate() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('🔒', style: TextStyle(fontSize: 40)),
            const SizedBox(height: 14),
            Text(
              _s.aiSignInTitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w800, color: _c.ink),
            ),
            const SizedBox(height: 8),
            Text(
              _s.aiSignInBody,
              textAlign: TextAlign.center,
              style: TextStyle(color: _c.muted, height: 1.4),
            ),
            const SizedBox(height: 20),
            BlockButton(
              label: _s.signInLabel,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const FarmerAuthScreen(),
              )),
            ),
          ],
        ),
      ),
    );
  }

  /// Everything above the question box. It scrolls as one page, so on a
  /// small phone a long chat can use the whole screen.
  Widget _page(Product? about, Widget? newChat) {
    final intro = about != null ? _s.askVarietyIntro : _s.askGeneralIntro;
    final suggestions =
        about != null ? _s.varietySuggestions : _s.generalSuggestions;
    final welcome =
        about != null ? _s.cassiaWelcomeAbout(about.name) : _s.cassiaWelcome;

    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.only(bottom: 12),
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(16, widget.embedded ? 8 : 14, 16, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.embedded)
                SizedBox(
                  height: 40,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '\u{1F916} ${_s.navAiAssistant}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: _c.ink),
                        ),
                      ),
                      ?newChat,
                    ],
                  ),
                ),
              Text(intro, style: TextStyle(color: _c.muted, fontSize: 14)),
            ],
          ),
        ),
        _suggestionRow(suggestions),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _cassiaBubble(_message(welcome, rtl: _s.isRtl)),
              for (final e in _entries)
                e.message.isUser
                    ? _userBubble(e)
                    : e.diagnosis != null
                        ? _cassiaDiagnosis(e.diagnosis!)
                        : _cassiaBubble(_message(e.message.text, rtl: e.message.isRtl)),
              if (_sending) _thinkingBubble(),
              if (_failure != null) _errorCard(_failure!),
              if (_entries.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    _s.aiDisclaimer,
                    textAlign: TextAlign.center,
                    style:
                        TextStyle(color: _c.muted, fontSize: 11, height: 1.4),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------ product banner

  Widget _productBanner(Product p) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: _c.green.withValues(alpha: 0.08),
      child: Row(
        children: [
          Icon(Icons.grass, size: 16, color: _c.green),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _s.askingAbout(p.name),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: _c.green, fontWeight: FontWeight.w700),
            ),
          ),
          if (!p.available) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _c.gold.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: _c.gold),
              ),
              child: Text(
                _s.notAvailableYet,
                style: TextStyle(
                    color: _c.goldInk,
                    fontWeight: FontWeight.w800,
                    fontSize: 11),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------- suggestions

  Widget _suggestionRow(List<AskSuggestion> suggestions) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 8, 14),
      child: Row(
        children: [for (final s in suggestions) _suggestion(s)],
      ),
    );
  }

  Widget _suggestion(AskSuggestion suggestion) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _c.card,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: _c.line),
          boxShadow: [BoxShadow(color: _c.line, offset: const Offset(0, 3))],
        ),
        child: Material(
          color: Colors.transparent,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _sendText(suggestion.question),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
              child: Text(
                suggestion.label,
                style: TextStyle(color: _c.ink, fontSize: 13),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------- messages

  Widget _message(String text, {required bool rtl, Color? color}) {
    return Text(
      text,
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      style: TextStyle(
        color: color ?? _c.ink,
        height: 1.65,
        fontSize: rtl ? 17 : 15,
      ),
    );
  }

  Widget _bubble({required bool mine, required Widget child}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: LayoutBuilder(
        builder: (context, box) => Align(
          alignment: mine
              ? AlignmentDirectional.centerEnd
              : AlignmentDirectional.centerStart,
          child: Container(
            constraints: BoxConstraints(maxWidth: box.maxWidth * 0.86),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: mine ? _solidGreen : _c.card,
              border: mine ? null : Border.all(color: _c.line),
              borderRadius: BorderRadiusDirectional.only(
                topStart: const Radius.circular(18),
                topEnd: const Radius.circular(18),
                bottomStart: Radius.circular(mine ? 18 : 4),
                bottomEnd: Radius.circular(mine ? 4 : 18),
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }

  Widget _userBubble(_Entry e) {
    return _bubble(
      mine: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (e.photos.isNotEmpty) _photoThumbRow(e.photos),
          if (e.message.text.isNotEmpty) ...[
            if (e.photos.isNotEmpty) const SizedBox(height: 6),
            _message(e.message.text, rtl: e.message.isRtl, color: Colors.white),
          ],
        ],
      ),
    );
  }

  Widget _photoThumbRow(List<CropPhoto> photos) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final p in photos)
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.memory(p.bytes,
                width: 64, height: 64, fit: BoxFit.cover, gaplessPlayback: true),
          ),
      ],
    );
  }

  /// One of Cassia's bubbles, signed with her name as in the design.
  Widget _cassiaBubble(Widget child) {
    return _bubble(
      mine: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _cassiaSignature(),
          child,
        ],
      ),
    );
  }

  /// A diagnosis reply: signed the same way as a text reply, but its cards
  /// carry their own styling, so they aren't wrapped in a bubble box.
  Widget _cassiaDiagnosis(CropDiagnosis d) {
    final imagesLeft = d.imagesRemainingToday;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cassiaSignature(),
          DiagnosisCards(diagnosis: d, strings: _s),
          if (imagesLeft != null)
            Text(
              '📷 ${_s.imagesLeft(imagesLeft)}',
              style: TextStyle(color: _c.muted, fontSize: 13),
            ),
        ],
      ),
    );
  }

  Widget _cassiaSignature() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Text(
        '\u{1F331} ${_s.cassiaName}',
        style:
            TextStyle(color: _c.green, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }

  Widget _thinkingBubble() {
    return _cassiaBubble(
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 10),
          Text(_s.thinking, style: TextStyle(color: _c.muted)),
        ],
      ),
    );
  }

  Widget _errorCard(AiFailure failure) {
    final (IconData icon, String title, String body) = switch (failure.kind) {
      AiFailureKind.notSetUp => (
          Icons.cloud_off,
          _s.askCassiaNotSetUp,
          _s.notSetUpBody
        ),
      AiFailureKind.offline => (
          Icons.wifi_off,
          _s.noConnectionTitle,
          _s.noConnectionBody
        ),
      AiFailureKind.notLoggedIn => (
          Icons.lock_outline,
          _s.aiSignInTitle,
          _s.aiSignInBody
        ),
      AiFailureKind.imageLimit => (
          Icons.photo_library_outlined,
          _s.imageLimitTitle,
          failure.imagesLeft > 0
              ? _s.imagesLeft(failure.imagesLeft)
              : _s.imageLimitBody
        ),
      AiFailureKind.other => (
          Icons.error_outline,
          _s.couldNotGetAnswer,
          _s.isRtl
              ? _s.somethingWentWrong
              : failure.serverMessage ?? _s.somethingWentWrong
        ),
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 8, 6),
      decoration: BoxDecoration(
        color: _c.card,
        border: Border.all(color: _c.line),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: _c.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style:
                      TextStyle(fontWeight: FontWeight.w800, color: _c.ink),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(body, style: TextStyle(color: _c.muted, height: 1.4)),
          if (failure.kind != AiFailureKind.notLoggedIn)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                onPressed: _retry,
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(_s.tryAgain),
              ),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- input

  Widget _stagedRow() {
    if (_staged.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        children: [
          for (final (i, p) in _staged.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Stack(
              clipBehavior: Clip.none,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(p.bytes,
                      width: 56, height: 56, fit: BoxFit.cover),
                ),
                PositionedDirectional(
                  top: -6,
                  end: -6,
                  child: GestureDetector(
                    onTap: () => setState(() => _staged.removeAt(i)),
                    child: Container(
                      width: 20,
                      height: 20,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: Color(0xAA000000),
                        shape: BoxShape.circle,
                      ),
                      child: const Text(
                        '×',
                        style: TextStyle(
                            color: Colors.white, fontSize: 12, height: 1),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _inputBar() {
    OutlineInputBorder border(Color color, [double width = 1]) {
      return OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: color, width: width),
      );
    }

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _stagedRow(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Tooltip(
                    message: _s.attachPhoto,
                    child: Material(
                      color: _c.card,
                      borderRadius: BorderRadius.circular(12),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: _sending ? null : _attach,
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 13),
                          child: Text('📷', style: TextStyle(fontSize: 20)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 1000,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendFromInput(),
                      style: TextStyle(color: _c.ink, fontSize: 15),
                      decoration: InputDecoration(
                        hintText: _s.typeYourQuestion,
                        hintStyle: TextStyle(color: _c.muted, fontSize: 15),
                        counterText: '',
                        isDense: true,
                        filled: true,
                        fillColor: _c.card,
                        contentPadding: const EdgeInsets.all(13),
                        border: border(_c.line),
                        enabledBorder: border(_c.line),
                        focusedBorder: border(_solidGreen, 1.5),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: _s.send,
                    child: Material(
                      color: _sending
                          ? _solidGreen.withValues(alpha: 0.5)
                          : _solidGreen,
                      borderRadius: BorderRadius.circular(12),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: _sending ? null : _sendFromInput,
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 17),
                          child: Icon(Icons.send, color: Colors.white, size: 20),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
