import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme.dart';
import '../../core/util.dart';
import '../../core/widgets.dart';
import '../../data/app_auth.dart';
import '../../data/queries.dart';
import '../../data/store.dart';

/// Everyone: see your own details and change your password.
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _pw = TextEditingController();
  final _pw2 = TextEditingController();
  bool _hide = true, _busy = false;
  String? _msg;
  bool _ok = false;

  @override
  void dispose() {
    _pw.dispose();
    _pw2.dispose();
    super.dispose();
  }

  Future<void> _change() async {
    if (_pw.text.length < 8) {
      setState(() {
        _ok = false;
        _msg = 'Use at least 8 characters.';
      });
      return;
    }
    if (_pw.text != _pw2.text) {
      setState(() {
        _ok = false;
        _msg = 'The two passwords do not match.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(password: _pw.text),
      );
      _pw.clear();
      _pw2.clear();
      _ok = true;
      _msg = 'Password changed. Use the new one next time you sign in.';
    } on AuthException catch (e) {
      _ok = false;
      _msg = e.message;
    } catch (_) {
      _ok = false;
      _msg = 'No internet connection. Try again when you are online.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final a = AppAuth.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('My Profile')),
      body: FutureBuilder<Rec?>(
        future: a.uid == null
            ? Future.value(null)
            : Store.byId('profiles', a.uid!),
        builder: (context, snap) {
          final p = snap.data;
          Widget row(String k, String? v) => (v == null || v.isEmpty)
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 100,
                        child: Text(
                          k,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          v,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
          return ListView(
            padding: const EdgeInsets.all(14),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      row('Name', a.name),
                      row('Role', label(a.role)),
                      row('Employee ID', str(p?['employee_code'])),
                      row('Email', str(p?['email'])),
                      row('Phone', str(p?['phone'])),
                      row(
                        'Joined',
                        p?['joining_date'] == null
                            ? null
                            : fmtDate(p?['joining_date']),
                      ),
                    ],
                  ),
                ),
              ),
              const SectionTitle('Change password'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _pw,
                        obscureText: _hide,
                        decoration: InputDecoration(
                          labelText: 'New password (min 8 characters)',
                          suffixIcon: IconButton(
                            icon: Icon(
                              _hide ? Icons.visibility : Icons.visibility_off,
                            ),
                            onPressed: () => setState(() => _hide = !_hide),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _pw2,
                        obscureText: _hide,
                        decoration: const InputDecoration(
                          labelText: 'Repeat new password',
                        ),
                      ),
                      if (_msg != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(
                            _msg!,
                            style: TextStyle(
                              color: _ok
                                  ? AppColors.statusConverted
                                  : AppColors.brandRedDark,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _busy ? null : _change,
                        child: _busy
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text('Change password'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
