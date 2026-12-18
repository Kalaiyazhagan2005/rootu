import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../auth/services/auth_api_service.dart';
import 'group_trip_detail_screen.dart';
import 'services/group_trip_api_service.dart';

class JoinGroupTripScreen extends StatefulWidget {
  final String currentUserId;
  const JoinGroupTripScreen({super.key, this.currentUserId = ''});

  @override
  State<JoinGroupTripScreen> createState() => _JoinGroupTripScreenState();
}

class _JoinGroupTripScreenState extends State<JoinGroupTripScreen> {
  final _codeController = TextEditingController();
  bool _isJoining = false;
  String? _error;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _submitJoin() async {
    final code = _codeController.text.trim().toUpperCase();
    if (code.length < 4) {
      setState(() => _error = 'Please enter a valid invite code.');
      return;
    }

    setState(() {
      _isJoining = true;
      _error = null;
    });

    final res = await GroupTripApiService.joinTripByCode(code);
    String uid = widget.currentUserId;
    if (res.success && uid.isEmpty) {
      final prof = await AuthApiService.getProfile();
      uid = prof.data?['id'] as String? ?? '';
    }
    if (!mounted) return;
    setState(() => _isJoining = false);

    if (res.success && res.data != null) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => GroupTripDetailScreen(
            tripId: res.data!.id,
            currentUserId: uid,
          ),
        ),
      );
    } else {
      setState(() => _error = res.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundCream,
      appBar: AppBar(
        backgroundColor: AppTheme.backgroundCream,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: AppTheme.primaryDark),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text(
          'Join Group Trip',
          style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 12),
              Center(
                child: Container(
                  width: 92,
                  height: 92,
                  decoration: const BoxDecoration(
                    color: AppTheme.mintSurface,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.groups_rounded,
                    size: 48,
                    color: AppTheme.primaryDark,
                  ),
                ),
              ),
              const SizedBox(height: 22),
              const Text(
                'Join Group Trip',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Enter the invite code shared\nby your friend',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  color: AppTheme.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 28),
              if (_error != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Text(_error!, style: const TextStyle(color: AppTheme.errorRed, fontSize: 13)),
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _codeController,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  hintText: 'Invite Code',
                  hintStyle: const TextStyle(color: AppTheme.textHint),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: AppTheme.inputBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: AppTheme.primaryDark, width: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 52,
                child: ElevatedButton(
                  onPressed: _isJoining ? null : _submitJoin,
                  child: _isJoining
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Join', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(height: 20),
              const Row(
                children: [
                  Expanded(child: Divider(color: AppTheme.inputBorder)),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: Text('OR', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                  ),
                  Expanded(child: Divider(color: AppTheme.inputBorder)),
                ],
              ),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('QR Code Scanner page design is pending.')),
                  );
                },
                icon: const Icon(Icons.qr_code_scanner_rounded, color: AppTheme.primaryDark),
                label: const Text(
                  'Scan QR Code',
                  style: TextStyle(color: AppTheme.primaryDark, fontWeight: FontWeight.w700),
                ),
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

