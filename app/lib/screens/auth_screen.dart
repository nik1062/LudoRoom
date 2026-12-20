import 'package:flutter/material.dart';
import 'package:ludo_room/state/app_state.dart';
import 'package:ludo_room/theme/app_theme.dart';
import 'package:ludo_room/widgets/app_button.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  bool _showEmailForm = false;
  bool _createAccount = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  void _openGuestDialog() {
    final AppState app = AppState.instance;
    final TextEditingController controller = TextEditingController(
      text: app.name.isNotEmpty && app.name != 'Guest' ? app.name : 'Player',
    );
    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('What should we call you?'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'Your name'),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              app.signInGuest(displayName: controller.text);
            },
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }

  Future<void> _submitEmail() async {
    final AppState app = AppState.instance;
    final bool ok = await app.signInEmail(
      email: _emailController.text,
      password: _passwordController.text,
      register: _createAccount,
    );
    if (ok && _createAccount && _nameController.text.trim().isNotEmpty) {
      await app.updateName(_nameController.text.trim());
    }
    if (!ok && mounted && app.lastError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(app.lastError!)),
      );
    }
  }

  Future<void> _submitGoogle() async {
    final AppState app = AppState.instance;
    final bool ok = await app.signInGoogle();
    if (!ok && mounted && app.lastError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(app.lastError!)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppState app = AppState.instance;
    final bool dark = Theme.of(context).brightness == Brightness.dark;

    return ListenableBuilder(
      listenable: app,
      builder: (BuildContext context, Widget? _) {
        return Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 20,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Container(
                        width: 88,
                        height: 88,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: <Color>[
                              AppColors.primary,
                              AppColors.primaryDark,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(26),
                          boxShadow: <BoxShadow>[
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.35),
                              blurRadius: 24,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.casino_rounded,
                          size: 46,
                          color: AppColors.accent,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Ludo Room',
                        style: Theme.of(context).textTheme.displaySmall?.copyWith(
                              color: dark ? AppColors.darkText : AppColors.primary,
                            ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Play with friends online or challenge smart bots offline.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: dark
                                  ? AppColors.darkMuted
                                  : AppColors.textMuted,
                            ),
                      ),
                      const SizedBox(height: 28),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              AppButton(
                                label: 'Play as guest',
                                icon: Icons.person_outline_rounded,
                                loading: app.busy,
                                onPressed: app.busy ? null : _openGuestDialog,
                              ),
                              const SizedBox(height: 12),
                              AppButton(
                                label: 'Continue with Google',
                                icon: Icons.g_mobiledata_rounded,
                                variant: AppButtonVariant.secondary,
                                loading: app.busy,
                                onPressed: app.busy ? null : _submitGoogle,
                              ),
                              const SizedBox(height: 12),
                              TextButton(
                                onPressed: () => setState(
                                  () => _showEmailForm = !_showEmailForm,
                                ),
                                child: Text(
                                  _showEmailForm
                                      ? 'Hide Email Sign-In'
                                      : 'Sign in with Email & Password',
                                ),
                              ),
                              if (_showEmailForm) ...<Widget>[
                                const Divider(height: 24),
                                if (_createAccount) ...<Widget>[
                                  TextField(
                                    controller: _nameController,
                                    textCapitalization: TextCapitalization.words,
                                    decoration: const InputDecoration(
                                      labelText: 'Display name',
                                      prefixIcon: Icon(Icons.badge_outlined),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                TextField(
                                  controller: _emailController,
                                  keyboardType: TextInputType.emailAddress,
                                  decoration: const InputDecoration(
                                    labelText: 'Email',
                                    prefixIcon: Icon(Icons.email_outlined),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                TextField(
                                  controller: _passwordController,
                                  obscureText: _obscurePassword,
                                  decoration: InputDecoration(
                                    labelText: 'Password',
                                    prefixIcon: const Icon(Icons.lock_outline),
                                    suffixIcon: IconButton(
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                      ),
                                      onPressed: () => setState(
                                        () => _obscurePassword = !_obscurePassword,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                AppButton(
                                  label: _createAccount
                                      ? 'Create Account'
                                      : 'Sign In',
                                  loading: app.busy,
                                  onPressed: app.busy ? null : _submitEmail,
                                ),
                                const SizedBox(height: 8),
                                TextButton(
                                  onPressed: () => setState(
                                    () => _createAccount = !_createAccount,
                                  ),
                                  child: Text(
                                    _createAccount
                                        ? 'Already have an account? Sign in'
                                        : 'New here? Create an account',
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
