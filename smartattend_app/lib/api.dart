// api.dart - HTTP client for the FastAPI backend (JWT auth, error handling, downloads)
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Api {
  Api._();
  static final Api I = Api._();

  // 10.0.2.2 = your PC when using the Android emulator.
  // On a real phone, enter your PC's LAN IP on the login screen, e.g. http://192.168.1.5:8000
  String baseUrl = 'http://10.0.2.2:8000';
  String? token;
  String? role;
  Map<String, dynamic>? user;
  late Dio dio;

  Future<void> init() async {
    final p = await SharedPreferences.getInstance();
    baseUrl = p.getString('base_url') ?? baseUrl;
    token = p.getString('token');
    role = p.getString('role');
    final u = p.getString('user');
    if (u != null) user = jsonDecode(u) as Map<String, dynamic>;
    _build();
  }

  void _build() {
    dio = Dio(BaseOptions(
      baseUrl: '$baseUrl/api',
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 40),
    ));
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      if (token != null) o.headers['Authorization'] = 'Bearer $token';
      h.next(o);
    }));
  }

  Future<void> setBaseUrl(String url) async {
    baseUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
    final p = await SharedPreferences.getInstance();
    await p.setString('base_url', baseUrl);
    _build();
  }

  Future<void> saveSession(Map data) async {
    token = data['access_token'];
    role = data['role'];
    user = Map<String, dynamic>.from(data['user']);
    final p = await SharedPreferences.getInstance();
    await p.setString('token', token!);
    await p.setString('role', role!);
    await p.setString('user', jsonEncode(user));
  }

  Future<void> logout() async {
    token = null; role = null; user = null;
    final p = await SharedPreferences.getInstance();
    await p.remove('token'); await p.remove('role'); await p.remove('user');
  }

  /// Turns any error into a readable message.
  String err(Object e) {
    if (e is DioException) {
      final d = e.response?.data;
      if (d is Map && d['detail'] != null) {
        final det = d['detail'];
        if (det is String) return det;
        if (det is List) return det.map((x) => x['msg']).join('; ');
      }
      if (e.type == DioExceptionType.connectionError || e.type == DioExceptionType.connectionTimeout) {
        return 'Cannot reach server at $baseUrl';
      }
      return e.message ?? 'Request failed';
    }
    return e.toString();
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? q}) async => (await dio.get(path, queryParameters: q)).data;
  Future<dynamic> post(String path, [dynamic body]) async => (await dio.post(path, data: body)).data;
  Future<dynamic> put(String path, [dynamic body]) async => (await dio.put(path, data: body)).data;
  Future<dynamic> delete(String path) async => (await dio.delete(path)).data;

  /// Downloads a protected file to the temp folder and returns its local path.
  Future<String> download(String path, String fileName) async {
    final dir = await getTemporaryDirectory();
    final safe = fileName.replaceAll(RegExp(r'[^\w.\- ]'), '_');
    final out = '${dir.path}/$safe';
    await dio.download(path, out);
    return out;
  }
}
