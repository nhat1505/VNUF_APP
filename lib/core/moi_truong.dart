const duAnTest = 'mfibuagolgouellgeozb';
const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
const phienBanTest = '0.9.1+2';
const emailHoTroTest = 'longnhat6042@gmail.com';

bool cauHinhTestHopLe(String url, String key) =>
    url == 'https://$duAnTest.supabase.co' &&
    key.startsWith('sb_publishable_') &&
    key.length > 15 &&
    key.trim() == key;
