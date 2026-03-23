'use client';
import { useRouter } from 'next/navigation';
import { signOut } from '@/lib/supabase';
import { useStore } from '@/hooks/use-store';
import { Header } from '@/components/layout/header';
import { Card } from '@/components/ui/card';
import { Button } from '@/components/ui/button';
import { LogOut, Store, MapPin, Scissors, Crown } from 'lucide-react';
const ROLES:Record<string,string>={owner:'مالك',manager:'مدير',staff:'موظف',tailor:'خيّاط'};
export default function Settings() {
  const r=useRouter(); const {store,member}=useStore();
  return <div><Header title="الإعدادات"/>
    <div className="p-4 space-y-4">
      <Card><div className="flex items-center gap-4 mb-4"><div className="w-14 h-14 rounded-2xl bg-gradient-to-br from-brand-400 to-brand-600 flex items-center justify-center text-white font-bold text-xl">{store?.name?.charAt(0)||'?'}</div><div><h2 className="text-lg font-bold">{store?.name}</h2><p className="text-sm text-srf-500">{member?.display_name} · {ROLES[member?.role||'']||''}</p></div></div><div className="space-y-2">{store?.phone&&<div className="flex items-center gap-3 text-sm"><Store className="w-4 h-4 text-srf-400"/><span dir="ltr">{store.phone}</span></div>}{store?.city&&<div className="flex items-center gap-3 text-sm"><MapPin className="w-4 h-4 text-srf-400"/><span>{store.city}</span></div>}</div></Card>
      <Card><div className="flex items-center gap-3 mb-3"><Crown className="w-5 h-5 text-brand-500"/><h3 className="text-base font-bold">الباقة</h3></div><div className="bg-brand-50 border border-brand-200 rounded-xl p-4 text-center"><p className="text-2xl font-bold text-brand-700">{store?.plan==='premium'?'بريميوم':'مجاني'}</p><p className="text-sm text-brand-600 mt-1">{store?.plan==='premium'?'١٩٩ ر.س/شهر':'مجاني'}</p></div></Card>
      <Card><div className="text-center py-4"><div className="w-12 h-12 mx-auto mb-3 rounded-2xl bg-brand-50 flex items-center justify-center"><Scissors className="w-6 h-6 text-brand-600"/></div><h3 className="text-base font-bold">خيّاط</h3><p className="text-xs text-srf-500 mt-1">v2.0 — نظام إدارة محلات الخياطة</p></div></Card>
      <Button variant="danger" size="lg" icon={<LogOut className="w-5 h-5"/>} onClick={async()=>{await signOut();r.replace('/login');}} className="w-full">تسجيل الخروج</Button>
    </div>
  </div>;
}
