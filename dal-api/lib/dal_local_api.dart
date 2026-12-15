export 'package:dal_api/dal_local_api.dart';
export 'package:dal_api/handlers/environemt.dart';
import 'dart:io';

import 'package:shelf/shelf.dart';

import 'package:shelf/shelf_io.dart' as shelf_io;

import 'handlers/handler_core.dart';

class DalLocalApi {
  DalLocalApi._();
  static final i = DalLocalApi._();
  Future<void> runApp() async {
    final handler = Pipeline()
        .addMiddleware(logRequests())
        .addHandler(HandlerCore().handleRequest);

    // Loopback only: the API runs inside the app and must not be reachable
    // from the local network.
    final server =
        await shelf_io.serve(handler, InternetAddress.loopbackIPv4, 8080);

    print('Serving at http://${server.address.host}:${server.port}');
  }
}
