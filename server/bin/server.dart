import 'dart:io';
import 'dart:convert';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

void main() async {
  final router = Router();

  // Health check endpoint
  router.get('/health', (Request request) {
    return Response.ok(
      jsonEncode({
        'status': 'ok',
        'message': 'Server is running',
        'timestamp': DateTime.now().toIso8601String(),
      }),
      headers: {'Content-Type': 'application/json'},
    );
  });

  // Root endpoint
  router.get('/', (Request request) {
    return Response.ok(
      jsonEncode({
        'message': 'Welcome to Secure Server',
        'endpoints': ['/health'],
      }),
      headers: {'Content-Type': 'application/json'},
    );
  });

  final handler = const Pipeline()
      .addMiddleware(logRequests())
      .addHandler(router.call);

  // Load SSL certificate and key
  final certPath = 'certs/server_cert.pem';
  final keyPath = 'certs/server_key.pem';

  final securityContext = SecurityContext()
    ..useCertificateChain(certPath)
    ..usePrivateKey(keyPath);

  final server = await HttpServer.bindSecure(
    InternetAddress.anyIPv4,
    8443,
    securityContext,
  );

  print('Secure server running at https://${server.address.host}:${server.port}');
  print('Health check endpoint: https://localhost:${server.port}/health');

  await for (final request in server) {
    _handleRequest(request, handler);
  }
}

Future<void> _handleRequest(HttpRequest request, Handler handler) async {
  final shelfRequest = Request(
    request.method,
    request.requestedUri,
    headers: _extractHeaders(request),
    body: request,
  );

  final response = await handler(shelfRequest);

  request.response.statusCode = response.statusCode;
  response.headers.forEach((key, value) {
    request.response.headers.add(key, value);
  });

  await response.read().forEach(request.response.add);
  await request.response.close();
}

Map<String, String> _extractHeaders(HttpRequest request) {
  final headers = <String, String>{};
  request.headers.forEach((name, values) {
    headers[name] = values.join(',');
  });
  return headers;
}
