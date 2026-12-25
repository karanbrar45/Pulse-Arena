import 'package:pulse_arena_client/pulse_arena_client.dart';
import 'package:serverpod_flutter/serverpod_flutter.dart';

/// The generated Serverpod client, shared by the whole app.
late final Client client;

/// The API address in use, for example https://pulsearena.api.serverpod.space/
late final String apiUrl;

/// Reads the server address (SERVER_URL define, or assets/config.json, which
/// the server rewrites for the hosted web app) and creates the client.
Future<void> initClient() async {
  apiUrl = await getServerUrl();
  client = Client(apiUrl)..connectivityMonitor = FlutterConnectivityMonitor();
}
