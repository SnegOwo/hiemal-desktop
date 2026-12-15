import 'dart:io';
import 'package:hiemal/pages/settings/settingheader.dart';
import 'package:flutter/material.dart';

class SettingSliverScreen extends StatelessWidget {
  final Widget? child;
  final List<Widget>? children;
  final bool showBackButton;
  final Widget? floatingActionButton;
  final String titleString;
  const SettingSliverScreen({
    Key? key,
    this.children,
    this.child,
    this.showBackButton = true,
    required this.titleString, this.floatingActionButton,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final isDesktop =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    return Scaffold(
      backgroundColor: isDesktop ? Colors.transparent : null,
      floatingActionButton: floatingActionButton,
      body: CustomScrollView(
        slivers: [
          SettingsSliverHeader(title: titleString, showBackButton: showBackButton),
          if (child != null) child!,
          if (children != null) ...children!,
        ],
      ),
    );
  }
}
