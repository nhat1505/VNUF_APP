import 'package:flutter_dotenv/flutter_dotenv.dart';

const duAnTest = 'mfibuagolgouellgeozb';
const duAnChinh = 'ocuqykkbohdkvbndutlc';
const _urlTuBuild = String.fromEnvironment('SUPABASE_URL');
const _keyTuBuild = String.fromEnvironment('SUPABASE_ANON_KEY');

String get supabaseUrl =>
    _urlTuBuild.isNotEmpty
        ? _urlTuBuild
        : (dotenv.isInitialized ? dotenv.env['SUPABASE_URL'] ?? '' : '');
String get supabaseAnonKey => _keyTuBuild.isNotEmpty
    ? _keyTuBuild
    : (dotenv.isInitialized ? dotenv.env['SUPABASE_ANON_KEY'] ?? '' : '');
bool get laBanTest => supabaseUrl == 'https://$duAnTest.supabase.co';
const phienBanTest = '0.9.1+3';
const emailHoTroTest = 'longnhat6042@gmail.com';

bool cauHinhTestHopLe(String url, String key) =>
    url == 'https://$duAnTest.supabase.co' &&
    key.startsWith('sb_publishable_') &&
    key.length > 15 &&
    key.trim() == key;

bool cauHinhHopLe(String url, String key) =>
    (url == 'https://$duAnTest.supabase.co' ||
        url == 'https://$duAnChinh.supabase.co') &&
    key.startsWith('sb_publishable_') &&
    key.length > 15 &&
    key.trim() == key;
