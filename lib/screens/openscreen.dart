import 'package:hiemal/constant.dart';
import 'package:hiemal/main.dart';
import 'package:hiemal/screens/homescreen.dart';
import 'package:hiemal/screens/intro/introscreen.dart';
import 'package:hiemal/user/user.dart';
import 'package:hiemal/widgets/customfuture.dart';
import 'package:hiemal_commons/hiemal_commons.dart';
import 'package:flutter/material.dart';

class OpenScreen extends StatefulWidget {
  final Node? notifNode;
  final Widget? loadWidget;
  const OpenScreen({Key? key, this.notifNode, this.loadWidget})
      : super(key: key);

  @override
  State<OpenScreen> createState() => _OpenScreenState();
}

class _OpenScreenState extends State<OpenScreen> {
  late Future<User> userFuture;

  @override
  void initState() {
    super.initState();
    userFuture = user.runPostInitialization();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      setUIStyle(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    return CFutureBuilder<User>(
      future: userFuture,
      done: (sp) {
        user = sp.data!;
        return Directionality(
          textDirection:
              user.pref.isRtl ? TextDirection.rtl : TextDirection.ltr,
          child: user.pref.firstTime
              ? (widget.loadWidget ?? IntroScreen())
              : HomeScreen(
                  notifNode: widget.notifNode,
                  loadWidget: widget.loadWidget,
                ),
        );
      },
      loadingChild: loadingStartup,
    );
  }
}
