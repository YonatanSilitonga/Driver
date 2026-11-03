import 'package:flutter/material.dart';
import '../../../services/api_client.dart';
import '../../../widgets/app_colors.dart';
import '../../../widgets/app_dialog.dart';

void showChangePasswordDialog(
  BuildContext context, {
  required Future<void> Function() onReloginRequired,
}) {
  final oldCtrl = TextEditingController();
  final newCtrl = TextEditingController();
  final confirmCtrl = TextEditingController();
  bool loading = false;

  AppDialog.showStateful(
    context: context,
    icon: Icons.lock_reset_rounded,
    iconColor: AppColors.navy,
    title: 'Ganti Password',
    builder: (dialogCtx, setDialogState) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: oldCtrl,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Password Lama',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: newCtrl,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Password Baru',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: confirmCtrl,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Konfirmasi Password Baru',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              AppDialog.cancelButton(
                label: 'Batal',
                onPressed: loading ? () {} : () => Navigator.pop(dialogCtx),
              ),
              const SizedBox(width: 8),
              AppDialog.actionButton(
                label: 'Simpan',
                color: AppColors.navy,
                onPressed: loading
                    ? () {}
                    : () async {
                        final old = oldCtrl.text.trim();
                        final newP = newCtrl.text;
                        final conf = confirmCtrl.text;
                        String? err;
                        if (old.isEmpty || newP.isEmpty) {
                          err = 'Semua field wajib diisi.';
                        } else if (newP.length < 6) {
                          err = 'Password baru minimal 6 karakter.';
                        } else if (newP != conf) {
                          err = 'Konfirmasi password tidak sama.';
                        }
                        if (err != null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(err),
                              backgroundColor: Colors.red,
                            ),
                          );
                          return;
                        }
                        setDialogState(() => loading = true);
                        try {
                          await ApiClient.changePassword(
                            oldPassword: old,
                            newPassword: newP,
                          );
                          if (!dialogCtx.mounted) return;
                          Navigator.pop(dialogCtx);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Password berhasil diubah. Silakan login ulang.',
                              ),
                              backgroundColor: AppColors.navy,
                            ),
                          );
                          await onReloginRequired();
                        } catch (e) {
                          if (!dialogCtx.mounted) return;
                          setDialogState(() => loading = false);
                          ScaffoldMessenger.of(dialogCtx).showSnackBar(
                            SnackBar(
                              content: Text(e.toString()),
                              backgroundColor: Colors.red,
                            ),
                          );
                        }
                      },
              ),
            ],
          ),
        ],
      );
    },
  ).then((_) {
    oldCtrl.dispose();
    newCtrl.dispose();
    confirmCtrl.dispose();
  });
}

