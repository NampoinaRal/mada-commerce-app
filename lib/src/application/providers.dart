import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

/// HTTP client shared by the requests of the app, closed with it.
///
/// Tests replace it with a `MockClient` of `package:http/testing.dart`.
final httpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});
