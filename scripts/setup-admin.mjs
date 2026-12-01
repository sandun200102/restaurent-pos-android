import { createClient } from '@supabase/supabase-js';

async function setupAdmin() {
  const { VITE_SUPABASE_URL: url, VITE_SUPABASE_ANON_KEY: publicKey,
    SUPABASE_SERVICE_ROLE_KEY: serviceKey, POS_ADMIN_EMAIL, POS_ADMIN_PASSWORD: password } = process.env;
  const email = POS_ADMIN_EMAIL?.trim().toLowerCase();
  if (!url || !publicKey || !serviceKey || !email || !password) {
    throw new Error('Set the project URL and public key in .env and complete .env.admin.');
  }
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || password.length < 12 || password.length > 128) {
    throw new Error('Use a valid admin email and a password of 12–128 characters.');
  }

  const options = { auth: { persistSession: false, autoRefreshToken: false } };
  const admin = createClient(url, serviceKey, options);
  const client = createClient(url, publicKey, options);
  const { error: schemaError } = await admin.from('profiles').select('id').limit(0);
  if (schemaError) throw new Error('Could not access profiles: ' + schemaError.message);

  const login = await client.auth.signInWithPassword({ email, password });
  let user = login.data.user;
  if (!user) {
    if (login.error?.code !== 'invalid_credentials') {
      throw new Error('Could not check the admin login: ' + login.error?.message);
    }
    const { data, error } = await admin.auth.admin.createUser({ email, password, email_confirm: true });
    if (error?.code === 'email_exists' || error?.code === 'user_already_exists') {
      throw new Error('This email already exists. Use its current password or a new admin email.');
    }
    if (error || !data.user) throw new Error('Could not create the Auth account: ' + error?.message);
    user = data.user;
  }

  const { data: profile, error: readError } = await admin.from('profiles')
    .select('role,active').eq('id', user.id).maybeSingle();
  if (readError) throw new Error('Could not read the admin profile: ' + readError.message);
  if (profile) {
    if (profile.role !== 'Admin' || !profile.active) {
      throw new Error('This email already has a POS profile with a different role or inactive status. Use a new admin email.');
    }
    console.log('Super Admin is already set up. Sign in to the POS with the configured credentials.');
    return;
  }

  const { error: insertError } = await admin.from('profiles')
    .insert({ id: user.id, email, role: 'Admin', active: true });
  if (insertError) throw new Error('Could not save the POS profile. Retry with the same credentials: ' + insertError.message);
  console.log('Super Admin is ready. Sign in to the POS with the configured credentials.');
}

setupAdmin().catch(error => {
  console.error(error.message);
  process.exitCode = 1;
});
