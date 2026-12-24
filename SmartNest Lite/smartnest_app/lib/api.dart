import 'dart:convert';

import 'package:http/http.dart' as http;  // [LINK] library that talks to Firebase over HTTPS
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';

class ApiException implements Exception {
  ApiException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Firebase Auth + Realtime Database through their REST APIs.
class Api {
  Api({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  String? _token;
  String? _refresh;
  DateTime _expires = DateTime.fromMillisecondsSinceEpoch(0);

  Future<bool> restoreLogin() async {
    final prefs = await SharedPreferences.getInstance();
    _refresh = prefs.getString('refresh');
    return _refresh != null;
  }

  Future<void> signIn(String email, String password) async {  // [LINK] sign in to Firebase
    final res = await _client.post(  // [LINK] send email + password
      Uri.parse('https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=$apiKey'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password, 'returnSecureToken': true}),
    ).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) throw ApiException('Wrong email or password');
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    await _store(data['idToken'], data['refreshToken'], data['expiresIn']);  // keep the token Firebase returned
  }

  Future<void> signOut() async {
    _token = null;
    _refresh = null;
    _expires = DateTime.fromMillisecondsSinceEpoch(0);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('refresh');
  }

  Future<void> _store(String token, String refresh, String seconds) async {
    _token = token;
    _refresh = refresh;
    _expires = DateTime.now().add(Duration(seconds: int.parse(seconds) - 120));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('refresh', refresh);
  }

  Future<Uri> _uri(String path, [Map<String, String> query = const {}]) async {  // [LINK] builds the Firebase address for every request
    if (DateTime.now().isAfter(_expires)) {
      final res = await _client.post(
        Uri.parse('https://securetoken.googleapis.com/v1/token?key=$apiKey'),
        body: {'grant_type': 'refresh_token', 'refresh_token': _refresh ?? ''},
      ).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) throw ApiException('Please sign out and sign in again');
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      await _store(data['id_token'], data['refresh_token'], data['expires_in']);
    }
    return Uri.parse('$databaseUrl/devices/$deviceId$path.json')  // [LINK] database address + device + path
        .replace(queryParameters: {...query, 'auth': _token!});  // [LINK] add the token, proves we are signed in
  }

  Future<Map<String, dynamic>> read(String path, [Map<String, String> query = const {}]) async {  // [LINK] read data from the cloud
    final res = await _client.get(await _uri(path, query)).timeout(const Duration(seconds: 10));  // [LINK] FIREBASE: GET = read
    if (res.statusCode != 200) throw ApiException('Cloud error ${res.statusCode}');
    final data = jsonDecode(res.body);
    return data is Map<String, dynamic> ? data : {};
  }

  /// Saves the new setting and logs the command, in one atomic write.
  Future<void> command(String key, Object value) async {  // [SAVE] called when a button is pressed
    final now = DateTime.now().millisecondsSinceEpoch;
    final res = await _client.patch(  // [SAVE] FIREBASE: PATCH = save to the cloud
      await _uri(''),
      body: jsonEncode({
        'settings/$key': value,  // [SAVE] the new setting, the gateway reads it
        'events/${now}_command': {'ts': now, 'type': 'command', 'device': key, 'value': value},  // [SAVE] log the command
      }),
    ).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) throw ApiException('Command not sent (${res.statusCode})');
  }
}

String dayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String clock(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
