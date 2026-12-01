import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';

import '../components/auth_form_scaffold.dart';
import '../components/padding_button.dart';
import '../components/text_input.dart';
import '../database/chat_data.dart';

class RegistrationScreen extends StatefulWidget {
  const RegistrationScreen({super.key});

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen> {
  String _email = '';
  String _name = '';
  String _password = '';
  bool _isLoading = false;

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _register() async {
    final name = _name.trim();
    final email = _email.trim();

    if (email.isEmpty || name.isEmpty || _password.trim().isEmpty) {
      _showMessage('Please enter your name, email, and password.');
      return;
    }

    if (!email.contains('@') || !email.contains('.')) {
      _showMessage('Please enter a valid email address.');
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

      final success = await chatData.register(name, email, _password);
      if (!mounted) return;

      if (success) {
        Navigator.pushNamedAndRemoveUntil(
          context,
          '/chat_list',
          (route) => false,
          arguments: {'net': chatData.network},
        );
      } else {
        _showMessage('Something went wrong. Please try again.');
      }
    } catch (error) {
      debugPrint('Registration failed: $error');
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
      icon: FontAwesomeIcons.userPlus,
      title: 'Create account',
      subtitle: 'Join Payamzone and start messaging instantly',
      formChildren: [
        TextInput(
          hintText: 'Enter your name',
          textInputAction: TextInputAction.next,
          onchange: (value) => _name = value,
        ),
        const SizedBox(height: 14),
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
            if (!_isLoading) _register();
          },
          onchange: (value) => _password = value,
        ),
        const SizedBox(height: 18),
        PaddingButton(
          ontap: () {
            if (!_isLoading) _register();
          },
          text: 'Register',
        ),
      ],
    );
  }
}
