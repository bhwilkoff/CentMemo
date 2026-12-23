// The Deno entry for delete-account; the logic and its notes are in apple.js.
// Deploy with verify_jwt off: handleDelete checks the session with Auth itself.
import 'jsr:@supabase/functions-js/edge-runtime.d.ts';
import { handleDelete } from './apple.js';

const env = {
  SUPABASE_URL: Deno.env.get('SUPABASE_URL'),
  SUPABASE_ANON_KEY: Deno.env.get('SUPABASE_ANON_KEY'),
  SUPABASE_SERVICE_ROLE_KEY: Deno.env.get('SUPABASE_SERVICE_ROLE_KEY'), // set by Supabase itself
  APPLE_TEAM_ID: Deno.env.get('APPLE_TEAM_ID'),
  APPLE_SIWA_KEY_ID: Deno.env.get('APPLE_SIWA_KEY_ID'),
  APPLE_SIWA_PRIVATE_KEY: Deno.env.get('APPLE_SIWA_PRIVATE_KEY'),
};

Deno.serve((req: Request) => handleDelete(req, { env }));
