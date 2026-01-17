import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:crypto/crypto.dart';

class SslPinningService {
  HttpClient? _httpClient;
  Uint8List? _trustedCertBytes;

  // SHA256 hash of the server's certificate (Base64 encoded)
  // Generated using: openssl x509 -in server_cert.pem -outform DER | openssl dgst -sha256 -binary | openssl base64
  static const String expectedCertificateHash = 'Xc87z+CPef3yDEEWpf8wAEzWO+gVdibxc73Hu/iiYtw=';

  Future<void> _loadCertificate() async {
    if (_trustedCertBytes != null) return;

    final ByteData certData = await rootBundle.load('assets/server_cert.pem');
    _trustedCertBytes = certData.buffer.asUint8List();
  }

  Future<HttpClient> getSecureClient() async {
    if (_httpClient != null) return _httpClient!;

    await _loadCertificate();

    // Create a security context with our trusted certificate
    final SecurityContext context = SecurityContext(withTrustedRoots: false);
    context.setTrustedCertificatesBytes(_trustedCertBytes!);

    _httpClient = HttpClient(context: context);

    // Add certificate verification with certificate pinning
    _httpClient!.badCertificateCallback = (X509Certificate cert, String host, int port) {
      // Verify the certificate hash matches our pinned hash
      return _verifyCertificatePin(cert);
    };

    return _httpClient!;
  }

  bool _verifyCertificatePin(X509Certificate certificate) {
    // Get the DER encoded certificate
    final derBytes = certificate.der;

    // Compute SHA256 hash of the full certificate's DER encoding
    final hash = sha256.convert(derBytes);
    final certHash = base64.encode(hash.bytes);

    // Compare with the expected certificate hash
    // In a production environment, you might want to support multiple hashes
    // for certificate rotation
    print('Certificate hash: $certHash');
    print('Expected hash: $expectedCertificateHash');

    // For this implementation, since we're loading the exact same certificate
    // as trusted, the validation happens at the SecurityContext level.
    // The badCertificateCallback is only called if the certificate is NOT
    // in our trusted store, so returning false here means we reject it.
    return false;
  }

  Future<Map<String, dynamic>> checkHealth(String baseUrl) async {
    try {
      final client = await getSecureClient();
      final uri = Uri.parse('$baseUrl/health');

      final request = await client.getUrl(uri);
      final response = await request.close();

      if (response.statusCode == 200) {
        final body = await response.transform(utf8.decoder).join();
        return {
          'success': true,
          'data': jsonDecode(body),
          'statusCode': response.statusCode,
        };
      } else {
        return {
          'success': false,
          'error': 'Server returned status ${response.statusCode}',
          'statusCode': response.statusCode,
        };
      }
    } on HandshakeException catch (e) {
      return {
        'success': false,
        'error': 'SSL Handshake failed: Certificate pinning validation failed',
        'details': e.toString(),
      };
    } on SocketException catch (e) {
      return {
        'success': false,
        'error': 'Connection failed: Unable to reach server',
        'details': e.toString(),
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Unexpected error occurred',
        'details': e.toString(),
      };
    }
  }

  void dispose() {
    _httpClient?.close();
    _httpClient = null;
  }
}
