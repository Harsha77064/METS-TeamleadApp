import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'face_camera.dart';
import 'ui.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({
    super.key,
    required this.api,
    required this.app,
    this.notice,
  });
  final Api api;
  final Widget Function() app;
  final String? notice;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _showPassword = false;
  bool _busy = false;
  late String? _error = widget.notice;

  @override
  void dispose() {
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final token = await widget.api.login(_code.text, _password.text);
      if (!mounted) return;
      _password.clear();
      await openPage<void>(
        context,
        FaceVerificationPage(
          api: widget.api,
          loginToken: token,
          app: widget.app,
        ),
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: surface,
    body: SafeArea(
      child: Form(
        key: _form,
        child: PageList(
          padding: EdgeInsets.zero,
          children: [
            Container(
              color: blue,
              padding: const EdgeInsets.fromLTRB(22, 32, 22, 25),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: surface,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(
                      Icons.location_on_outlined,
                      color: lightBlue,
                      size: 25,
                    ),
                  ),
                  const SizedBox(height: 12),
                  title('FieldForce', size: 30),
                  const SizedBox(height: 5),
                  const Caption('Team Lead', color: textMain),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const _Step('1', 'Team Lead ID', active: true),
                      Expanded(
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 10),
                          height: 1,
                          color: line,
                        ),
                      ),
                      const _Step('2', 'Face check'),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _code,
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    autofillHints: const [AutofillHints.username],
                    inputFormatters: [
                      FilteringTextInputFormatter.deny(RegExp(r'\s')),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Team Lead ID',
                      hintText: 'e.g. TL-2041',
                    ),
                    validator: (value) => (value?.trim().isEmpty ?? true)
                        ? 'Enter a Team Lead ID.'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _password,
                    obscureText: !_showPassword,
                    autofillHints: const [AutofillHints.password],
                    validator: (value) => (value?.isEmpty ?? true)
                        ? 'Enter your password.'
                        : null,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _continue(),
                    decoration: InputDecoration(
                      labelText: 'Password',
                      suffixIcon: IconButton(
                        tooltip: _showPassword
                            ? 'Hide password'
                            : 'Show password',
                        onPressed: () =>
                            setState(() => _showPassword = !_showPassword),
                        icon: Icon(
                          _showPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_error case final error?) ...[
                    Semantics(
                      liveRegion: true,
                      child: Caption(error, color: salmon, bold: true),
                    ),
                    const SizedBox(height: 10),
                  ],
                  primary(
                    _busy ? 'Checking…' : 'Continue to face check',
                    _busy ? null : _continue,
                  ),
                  const SizedBox(height: 16),
                  const Panel(
                    color: background,
                    child: Note(
                      'Sign in with the Team Lead ID and password from your admin. '
                      'Forgot your password? Ask your admin to reset it.',
                      icon: Icons.info_outline,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
    bottomNavigationBar: const SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.all(12),
        child: Text(
          'v1.1 · FieldForce Team Lead',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: muted),
        ),
      ),
    ),
  );
}

class _Step extends StatelessWidget {
  const _Step(this.number, this.label, {this.active = false});
  final String number, label;
  final bool active;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      CircleAvatar(
        radius: 11,
        backgroundColor: active ? blue : line,
        child: Text(
          number,
          style: const TextStyle(color: textMain, fontSize: 11),
        ),
      ),
      const SizedBox(width: 6),
      Caption(label, color: active ? textMain : muted, bold: active),
    ],
  );
}

enum _FaceState { ready, checking, failed }

class FaceVerificationPage extends StatefulWidget {
  const FaceVerificationPage({
    super.key,
    required this.api,
    required this.loginToken,
    required this.app,
  });
  final Api api;
  final String loginToken;
  final Widget Function() app;
  @override
  State<FaceVerificationPage> createState() => _FaceVerificationPageState();
}

class _FaceVerificationPageState extends State<FaceVerificationPage> {
  _FaceState _state = _FaceState.ready;
  Uint8List? _selfie;
  String? _error;
  int _camera = 0;

  Future<void> _verify() async {
    final selfie = _selfie;
    if (selfie == null || _state == _FaceState.checking) return;
    setState(() {
      _state = _FaceState.checking;
      _error = null;
    });
    try {
      final matched = await widget.api.verifyFace(widget.loginToken, selfie);
      if (!mounted) return;
      if (matched) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute<void>(builder: (_) => widget.app()),
          (_) => false,
        );
        return;
      }
      setState(() {
        _state = _FaceState.failed;
        _error = 'Face not matched. Only the registered employee can sign in.';
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.status == 401) {
        // The face-check token expired or was used: start again.
        Navigator.of(context).pop();
        notify(context, e.message);
        return;
      }
      setState(() {
        _state = _FaceState.failed;
        _error = e.message;
      });
    }
  }

  void _retake() => setState(() {
    _state = _FaceState.ready;
    _selfie = null;
    _error = null;
    _camera++;
  });

  @override
  Widget build(BuildContext context) {
    final checking = _state == _FaceState.checking;
    return Scaffold(
      backgroundColor: surface,
      appBar: pageBar(
        'Face verification',
        trailing: const Caption('Step 2 of 2'),
      ),
      body: PageList(
        children: [
          const SizedBox(height: 8),
          Center(
            child: Column(
              children: [
                title(
                  checking
                      ? 'Checking your face…'
                      : _state == _FaceState.failed
                      ? 'Face not verified'
                      : 'Look at the camera',
                  size: 19,
                ),
                const SizedBox(height: 5),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14),
                  child: Text(
                    'Keep your face inside the circle, in good light.\nRemove mask, cap or sunglasses.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: muted, fontSize: 13, height: 1.45),
                  ),
                ),
              ],
            ),
          ),
          FaceCamera(
            key: ValueKey(_camera),
            onPhotoChanged: (photo) => setState(() {
              _selfie = photo;
              _error = null;
              if (_state == _FaceState.failed) _state = _FaceState.ready;
            }),
            capturedLabel: 'Selfie ready to send for verification.',
          ),
          if (_error case final error?)
            Semantics(
              liveRegion: true,
              child: Caption(error, color: salmon, bold: true),
            ),
          const Panel(
            color: background,
            child: Column(
              children: [
                _FaceCheck('Match with HR-enrolled photo', 'On server'),
                _FaceCheck('Role: Team Lead', 'On server'),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: ActionBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_state == _FaceState.failed)
              primary('Retake selfie', _retake)
            else
              primary(
                checking ? 'Verifying…' : 'Verify and sign in',
                _selfie == null || checking ? null : _verify,
              ),
            const SizedBox(height: 4),
            const Text(
              'Your selfie is sent securely to verify your identity.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _FaceCheck extends StatelessWidget {
  const _FaceCheck(this.label, this.state);
  final String label, state;
  @override
  Widget build(BuildContext context) {
    final color = switch (state) {
      'Passed' => green,
      'On server' => lightBlue,
      'Failed' => salmon,
      _ => muted,
    };
    final icon = switch (state) {
      'Passed' || 'On server' => Icons.check_circle_outline,
      'Failed' => Icons.cancel_outlined,
      _ => Icons.circle_outlined,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 9),
          Expanded(child: Caption(label, color: textMain)),
          const SizedBox(width: 7),
          Caption(state, color: color, bold: true),
        ],
      ),
    );
  }
}
