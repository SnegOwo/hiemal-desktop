import 'dart:convert';
import 'dart:io';

import 'package:hiemal/cache/cachemanager.dart';
import 'package:hiemal/constant.dart';
import 'package:hiemal/generated/l10n.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/pages/settings/customsettings.dart';
import 'package:hiemal/pages/settings/optiontile.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/util/file_service.dart';
import 'package:hiemal/util/streamutils.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class BackUpAndRestorePage extends StatefulWidget {
  const BackUpAndRestorePage({super.key});

  @override
  State<BackUpAndRestorePage> createState() => _BackUpAndRestorePageState();
}

class _BackUpAndRestorePageState extends State<BackUpAndRestorePage> {
  final version = 1;
  final dateFormat = DateFormat('dd_MM_yyyy_HH_mm_ss_sss');
  Future<void> _backUp() async {
    final data = await CacheManager.instance.getBackUpData();
    final name =
        'V_${version}_Hiemal_${dateFormat.format(DateTime.now())}.json';
    final result = await showConfirmationDialog(
      context: context,
      alertTitle: S.current.Backup_Confirmation,
      desc: S.current.Backup_Confirmation_Desc,
      addtionalActions: [],
    );
    if (result) {
      try {
        await FileStorage.writeFile(data, name);
        showToast(S.current.BackUpFileSaved);
        return;
      } catch (e) {}
      // Provide feedback to user if backup fails
      // However, not exactly sure how to go about the localization since
      // I don't have an account and experience with Localizely.
      showToast("backup didn't work ☁️");
    }
  }

  Future<void> _restore() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles();

      if (result != null) {
        var path = result.files.single.path;
        if (path != null) {
          File file = File(path);
          final bytes = await file.readAsBytes();
          
          // Use utf8.decode to properly handle special characters (tildes, ñ, emojis, etc.)
          final data = utf8.decode(bytes);
          
          final result = await CacheManager.instance.restoreData(data);
          if (result) {
            user = await User.getInstance();
            await user.refreshAuthStatus();
            await StreamUtils.i.init();
            await showToast(S.current.Restore_Sucess);
            restartApp(context);
          } else {
            showToast(S.current.Restore_fail);
          }
          return;
        }
      }
    } catch (e) {
      print('Restore error: $e');
    }
    showToast(S.current.Cancelled_Restore);
  }

  @override
  Widget build(BuildContext context) {
    return SettingSliverScreen(
      titleString: S.current.Backup_And_Restore,
      children: [
        SliverList.list(
          children: [
            SettingsGroup(children: [
            OptionTile(
              text: S.current.Backup,
              desc: S.current.Backup_Desc,
              grouped: true,
              trailing: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Icon(Icons.backup),
              ),
              onPressed: _backUp,
            ),
            OptionTile(
              text: S.current.Restore,
              desc: S.current.Restore_desc,
              grouped: true,
              trailing: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Icon(Icons.restore),
              ),
              onPressed: _restore,
            ),
            ]),
          ],
        ),
      ],
    );
  }
}
