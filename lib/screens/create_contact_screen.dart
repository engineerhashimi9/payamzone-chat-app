import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:modal_progress_hud_nsn/modal_progress_hud_nsn.dart';
import 'package:provider/provider.dart';

import '../components/padding_button.dart';
import '../components/text_input.dart';
import '../database/chat_data.dart';
import '../theme/app_theme.dart';

class CreateContactScreen extends StatefulWidget {
  const CreateContactScreen({super.key});

  @override
  State<CreateContactScreen> createState() => _CreateContactScreenState();
}

class _CreateContactScreenState extends State<CreateContactScreen> {
  String _name = '';
  String _email = '';
  String? _loadError;
  bool _isLoading = false;

  Future<void> createContact() async {
    final trimmedName = _name.trim();
    final trimmedEmail = _email.trim();

    if (trimmedName.isEmpty || trimmedEmail.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter both name and email.')),
      );
      return;
    }

    if (!trimmedEmail.contains('@') || !trimmedEmail.contains('.')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid email address.')),
      );
      return;
    }

    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      await context.read<ChatData>().addContact({
        'name': trimmedName,
        'email': trimmedEmail,
      });

      if (!mounted) return;

      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _loadError = 'Unable to save contact. Please check the details.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final trimmedName = _name.trim();
    final initial = trimmedName.isEmpty ? null : trimmedName[0].toUpperCase();

    return Scaffold(
      backgroundColor: palette.canvas,
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.pop(context),
          icon: const FaIcon(FontAwesomeIcons.arrowLeft, size: 18),
        ),
        title: const Text('New contact'),
      ),
      body: ModalProgressHUD(
        inAsyncCall: _isLoading,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: initial != null
                          ? LinearGradient(
                              colors: [
                                palette.sentBubbleStart,
                                palette.sentBubbleEnd,
                              ],
                            )
                          : null,
                      color: initial == null ? palette.accentSoft : null,
                    ),
                    child: Center(
                      child: initial != null
                          ? Text(
                              initial,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 38,
                                fontWeight: FontWeight.w800,
                              ),
                            )
                          : FaIcon(
                              FontAwesomeIcons.userPlus,
                              size: 38,
                              color: palette.accentStrong,
                            ),
                    ),
                  ),
                ),
                const SizedBox(height: 28),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: palette.surfaceCard,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: palette.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextInput(
                        hintText: "Name",
                        textInputAction: TextInputAction.next,
                        onchange: (value) => setState(() => _name = value),
                      ),
                      const SizedBox(height: 14),
                      TextInput(
                        hintText: "Email",
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) {
                          if (!_isLoading) createContact();
                        },
                        onchange: (value) => _email = value,
                      ),
                      if (_loadError != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _loadError!,
                          style: const TextStyle(
                            color: Color(0xFFEF4444),
                            fontSize: 13.5,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                      const SizedBox(height: 18),
                      PaddingButton(
                        ontap: () {
                          if (!_isLoading) createContact();
                        },
                        text: "Create Contact",
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
