'use client';
import { createContext, useContext, useEffect, useState, ReactNode } from 'react';
import { supabase } from '@/lib/supabase';
import type { User } from '@supabase/supabase-js';

interface Store { id:string; name:string; plan:string; owner_id:string; phone:string|null; city:string|null; }
interface Member { id:string; store_id:string; user_id:string; role:string; display_name:string; }

interface Ctx {
  user: User|null; store: Store|null; member: Member|null; loading: boolean;
  isPremium: boolean; role: string|null; refresh: () => Promise<void>;
}

const StoreCtx = createContext<Ctx>({ user:null, store:null, member:null, loading:true, isPremium:false, role:null, refresh:async()=>{} });

export function StoreProvider({ children }: { children: ReactNode }) {
  const [user, setUser] = useState<User|null>(null);
  const [store, setStore] = useState<Store|null>(null);
  const [member, setMember] = useState<Member|null>(null);
  const [loading, setLoading] = useState(true);

  async function load() {
    try {
      const { data:{ user:u } } = await supabase.auth.getUser();
      if (!u) { setLoading(false); return; }
      setUser(u);

      const { data:m } = await supabase.from('store_members').select('*').eq('user_id', u.id).eq('is_active', true).limit(1).single();
      if (m) {
        setMember(m);
        const { data:s } = await supabase.from('stores').select('*').eq('id', m.store_id).single();
        if (s) setStore(s);
      }
    } catch(e) { console.error('Store load:', e); }
    setLoading(false);
  }

  useEffect(() => { load(); }, []);

  return (
    <StoreCtx.Provider value={{ user, store, member, loading, isPremium: store?.plan === 'premium', role: member?.role || null, refresh: load }}>
      {children}
    </StoreCtx.Provider>
  );
}

export const useStore = () => useContext(StoreCtx);
