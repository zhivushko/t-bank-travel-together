import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'api_client.dart';

class Traveller {
  const Traveller(this.id, this.name);

  factory Traveller.fromJson(Json json) =>
      Traveller(json['id'] as String, json['name'] as String);

  final String id;
  final String name;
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

  Future<void> logout() async {
    await _storage.delete(key: _tokenKey);
    api.token = null;
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.login});

  final Future<void> Function(String phone, String name) login;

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
    if (name.isEmpty) return 'Введите имя';
    if (name.length < 2) return 'Введите не менее двух символов';
    if (!RegExp(r"^[A-Za-zА-Яа-яЁё][A-Za-zА-Яа-яЁё .'-]*$").hasMatch(name)) {
      return 'Начните имя с буквы. Допустимы буквы, пробелы, дефис, точка и апостроф';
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

  @override
  void dispose() {
    _phone.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Путешествуем вместе')),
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
                Text('Вход', style: Theme.of(context).textTheme.headlineMedium),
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
                            labelText: 'Номер телефона',
                          ),
                          validator: (_) =>
                              RegExp(r'^\+7\d{10}$').hasMatch(_normalizedPhone)
                              ? null
                              : 'Введите номер в формате +7XXXXXXXXXX',
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _name,
                          textCapitalization: TextCapitalization.words,
                          autofillHints: const [AutofillHints.name],
                          maxLength: 100,
                          decoration: const InputDecoration(labelText: 'Имя'),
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
                  child: Text(_busy ? 'Входим…' : 'Войти'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
