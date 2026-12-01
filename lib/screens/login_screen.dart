import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';

import '../components/auth_form_scaffold.dart';
import '../components/padding_button.dart';
import '../components/text_input.dart';
import '../database/chat_data.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _isLoading = false;
  String _email = '';
  String _password = '';

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _login() async {
    final email = _email.trim();
    if (email.isEmpty || _password.isEmpty) {
      _showMessage('Please enter your email and password.');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final chatData = context.read<ChatData>();
      final hasInternet = await chatData.network.checkInternet();
      if (!mounted) return;

      if (!hasInternet) {
        _showMessage('No internet connection.');
        return;
      }

      final success = await chatData.login(email, _password);
      if (!mounted) return;

      if (success) {
        Navigator.pushNamedAndRemoveUntil(
          context,
          '/chat_list',
          (route) => false,
          arguments: {'net': chatData.network},
        );
      } else {
        _showMessage('Login failed. Check your credentials.');
      }
    } catch (_) {
      if (mounted) {
        _showMessage('Something went wrong. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthFormScaffold(
      isLoading: _isLoading,
      icon: FontAwesomeIcons.comments,
      heroTag: 'logo',
      title: 'Welcome back',
      subtitle: 'Log in to continue your conversations',
      formChildren: [
        TextInput(
          hintText: 'Enter your email',
          textInputAction: TextInputAction.next,
          onchange: (value) => _email = value,
        ),
        const SizedBox(height: 14),
        TextInput(
          hintText: 'Enter your password',
          obsecure: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) {
            if (!_isLoading) _login();
          },
          onchange: (value) => _password = value,
        ),
        const SizedBox(height: 18),
        PaddingButton(
          ontap: () {
            if (!_isLoading) _login();
          },
          text: 'Log In',
        ),
      ],
    );
  }
}
