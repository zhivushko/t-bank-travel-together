import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../l10n/app_strings.dart';
import 'api_client.dart';

class Traveller {
  const Traveller(this.id, this.name, {this.phone, this.avatarUrl});

  factory Traveller.fromJson(Json json) => Traveller(
    json['id'] as String,
    json['name'] as String,
    phone: json['phone'] as String?,
    avatarUrl: json['avatar_url'] as String?,
  );

  final String id;
  final String name;
  final String? phone;
  final String? avatarUrl;
}

class AuthRepository {
  AuthRepository(this.api, {FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(encryptedSharedPreferences: true),
          );

  static const _tokenKey = 'travel_access_token';
  final FlutterSecureStorage _storage;
  final ApiClient api;

  Future<Traveller?> restore() async {
    api.token = await _storage.read(key: _tokenKey);
    if (api.token == null) return null;
    return Traveller.fromJson(await api.request('GET', '/users/me'));
  }

  Future<Traveller> login(String phone, String name) async {
    final response = await api.request(
      'POST',
      '/auth/login',
      body: {'phone': phone, 'name': name},
    );
    final user = Traveller.fromJson(response['user'] as Json);
    final token = response['access_token'] as String;
    await _storage.write(key: _tokenKey, value: token);
    api.token = token;
    return user;
  }

  Future<Traveller> updateProfile({String? name, String? avatarUrl}) async {
    final payload = <String, dynamic>{
      'name': ?name,
      'avatar_url': ?avatarUrl,
    };
    return Traveller.fromJson(
      await api.request('PATCH', '/users/me', body: payload),
    );
  }

  Future<void> logout() async {
    await _storage.delete(key: _tokenKey);
    api.token = null;
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.login,
    this.onDemoLogin,
    this.serverUrl,
    this.onConfigureServerUrl,
  });

  final Future<void> Function(String phone, String name) login;
  final Future<void> Function()? onDemoLogin;
  final String? serverUrl;
  final Future<void> Function(String? url)? onConfigureServerUrl;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController(text: '+7');
  final _name = TextEditingController();
  bool _busy = false;
  String? _error;

  String get _normalizedPhone =>
      _phone.text.trim().replaceAll(RegExp(r'[\s()-]'), '');

  String get _normalizedName =>
      _name.text.trim().replaceAll(RegExp(r'\s+'), ' ');

  String? _validateName(String? _) {
    final name = _normalizedName;
    if (name.isEmpty) return AppStrings.nameEmpty;
    if (name.length < 2) return AppStrings.nameTooShort;
    if (!RegExp(r"^[A-Za-zА-Яа-яЁё][A-Za-zА-Яа-яЁё .'-]*$").hasMatch(name)) {
      return AppStrings.nameInvalidChars;
    }
    return null;
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.login(_normalizedPhone, _normalizedName);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openServerConfigDialog() async {
    final configure = widget.onConfigureServerUrl;
    if (configure == null) return;
    final controller = TextEditingController(text: widget.serverUrl ?? '');
    String? validationError;

    final result = await showDialog<String?>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text(AppStrings.serverConfigTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: controller,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: InputDecoration(
                  hintText: AppStrings.serverConfigHint,
                  errorText: validationError,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                AppStrings.serverConfigHelper,
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text(AppStrings.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(''),
              child: const Text(AppStrings.demoQuickLogin),
            ),
            FilledButton(
              onPressed: () {
                final raw = controller.text.trim();
                if (raw.isNotEmpty) {
                  final candidate = raw.contains('://') ? raw : 'https://$raw';
                  final parsed = Uri.tryParse(candidate);
                  if (parsed == null || parsed.host.isEmpty) {
                    setDialogState(
                      () => validationError = AppStrings.serverConfigInvalid,
                    );
                    return;
                  }
                }
                Navigator.of(dialogContext).pop(raw);
              },
              child: const Text(AppStrings.save),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (result == null || !mounted) return;
    await configure(result.isEmpty ? null : result);
  }

  @override
  void dispose() {
    _phone.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(AppStrings.appTitle)),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.all(24),
              shrinkWrap: true,
              children: [
                Text(
                  AppStrings.loginTitle,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 24),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          controller: _phone,
                          keyboardType: TextInputType.phone,
                          autofillHints: const [AutofillHints.telephoneNumber],
                          decoration: const InputDecoration(
                            labelText: AppStrings.phoneLabel,
                          ),
                          validator: (_) =>
                              RegExp(r'^\+7\d{10}$').hasMatch(_normalizedPhone)
                              ? null
                              : AppStrings.phoneInvalid,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _name,
                          textCapitalization: TextCapitalization.words,
                          autofillHints: const [AutofillHints.name],
                          maxLength: 100,
                          decoration: const InputDecoration(
                            labelText: AppStrings.nameLabel,
                          ),
                          validator: _validateName,
                          onFieldSubmitted: (_) => _submit(),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_error != null) Text(_error!),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: Text(
                    _busy ? AppStrings.signingIn : AppStrings.signIn,
                  ),
                ),
                if (widget.onDemoLogin != null) ...[
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            setState(() {
                              _busy = true;
                              _error = null;
                            });
                            try {
                              await widget.onDemoLogin!();
                            } catch (error) {
                              if (mounted) setState(() => _error = '$error');
                            } finally {
                              if (mounted) setState(() => _busy = false);
                            }
                          },
                    child: const Text(AppStrings.demoQuickLogin),
                  ),
                ],
                if (widget.onConfigureServerUrl != null) ...[
                  const SizedBox(height: 12),
                  TextButton.icon(
                    onPressed: _busy ? null : _openServerConfigDialog,
                    icon: const Icon(Icons.dns_outlined, size: 18),
                    label: Text(
                      widget.serverUrl != null && widget.serverUrl!.isNotEmpty
                          ? AppStrings.serverModeRemote(widget.serverUrl!)
                          : AppStrings.serverConfigButton,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
