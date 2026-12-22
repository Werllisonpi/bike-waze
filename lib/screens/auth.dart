import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.configurado,
    required this.aoEntrar,
    required this.aoDemonstrar,
  });

  final bool configurado;
  final VoidCallback aoEntrar;
  final VoidCallback aoDemonstrar;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _nome = TextEditingController();
  final _email = TextEditingController();
  final _senha = TextEditingController();
  bool _cadastro = false;
  bool _ocupado = false;
  String? _erro;

  Future<void> _enviar() async {
    final email = _email.text.trim();
    if (!email.contains('@') ||
        _senha.text.length < 6 ||
        (_cadastro && _nome.text.trim().isEmpty)) {
      setState(() => _erro =
          'Preencha os campos. A senha precisa de 6 ou mais caracteres.');
      return;
    }
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      final auth = Supabase.instance.client.auth;
      final r = _cadastro
          ? await auth.signUp(
              email: email,
              password: _senha.text,
              data: {'nome': _nome.text.trim()})
          : await auth.signInWithPassword(email: email, password: _senha.text);
      if (!mounted) return;
      if (r.session != null) {
        widget.aoEntrar();
        return;
      }
      _erro = 'Confirme o e-mail recebido e depois toque em Entrar.';
      _cadastro = false;
    } on AuthException catch (e) {
      _erro = e.message;
    } catch (_) {
      _erro = 'Sem conexão. Verifique a internet.';
    }
    if (mounted) setState(() => _ocupado = false);
  }

  @override
  void dispose() {
    _nome.dispose();
    _email.dispose();
    _senha.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.directions_bike, size: 64),
                  Text('Bike Waze',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 24),
                  if (!widget.configurado)
                    const Text(
                      'Este APK foi gerado sem as chaves do Supabase. '
                      'Só o modo demonstração está disponível.',
                      textAlign: TextAlign.center,
                    )
                  else ...[
                    if (_cadastro)
                      TextField(
                        controller: _nome,
                        maxLength: 40,
                        decoration: const InputDecoration(
                            labelText: 'Nome ou apelido'),
                      ),
                    TextField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      decoration: const InputDecoration(labelText: 'E-mail'),
                    ),
                    TextField(
                      controller: _senha,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: 'Senha'),
                    ),
                    if (_erro != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(_erro!,
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error)),
                      ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _ocupado ? null : _enviar,
                      child: Text(_cadastro ? 'Criar conta' : 'Entrar'),
                    ),
                    TextButton(
                      onPressed: _ocupado
                          ? null
                          : () => setState(() => _cadastro = !_cadastro),
                      child: Text(
                          _cadastro ? 'Já tenho conta' : 'Criar conta nova'),
                    ),
                  ],
                  const SizedBox(height: 16),
                  OutlinedButton(
                    onPressed: _ocupado ? null : widget.aoDemonstrar,
                    child: const Text('Modo demonstração (dados fictícios)'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
