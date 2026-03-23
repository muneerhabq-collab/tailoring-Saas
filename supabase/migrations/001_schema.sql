-- =============================================
-- خيّاط SaaS v2 — Simplified Schema
-- 2 Plans: Free (محدود) + Premium (كامل)
-- =============================================

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- =============================================
-- 1. STORES (المحلات) — بدال tenants عشان أبسط
-- =============================================
CREATE TABLE stores (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  name TEXT NOT NULL DEFAULT 'محل جديد',
  plan TEXT NOT NULL DEFAULT 'free' CHECK (plan IN ('free', 'premium')),
  owner_id UUID NOT NULL,
  phone TEXT,
  city TEXT DEFAULT 'الرياض',
  settings JSONB DEFAULT '{}'::JSONB,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- =============================================
-- 2. STORE MEMBERS (أعضاء المحل)
-- =============================================
CREATE TABLE store_members (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  store_id UUID REFERENCES stores(id) ON DELETE CASCADE NOT NULL,
  user_id UUID NOT NULL,
  role TEXT NOT NULL DEFAULT 'staff' CHECK (role IN ('owner', 'manager', 'staff', 'tailor')),
  display_name TEXT NOT NULL DEFAULT 'موظف',
  is_active BOOLEAN DEFAULT true,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE(store_id, user_id)
);

CREATE INDEX idx_members_user ON store_members(user_id);
CREATE INDEX idx_members_store ON store_members(store_id);

-- =============================================
-- 3. CUSTOMERS (العملاء)
-- =============================================
CREATE TABLE customers (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  store_id UUID REFERENCES stores(id) ON DELETE CASCADE NOT NULL,
  name TEXT NOT NULL,
  phone TEXT NOT NULL,
  email TEXT,
  notes TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX idx_customers_store ON customers(store_id);

-- =============================================
-- 4. MEASUREMENTS (المقاسات + تفاصيل التصميم)
-- =============================================
CREATE TABLE measurements (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  customer_id UUID REFERENCES customers(id) ON DELETE CASCADE NOT NULL,
  store_id UUID REFERENCES stores(id) ON DELETE CASCADE NOT NULL,
  label TEXT NOT NULL DEFAULT 'مقاس أساسي',
  -- القياسات
  chest NUMERIC, shoulder NUMERIC, sleeve_length NUMERIC,
  sleeve_width NUMERIC, body_length NUMERIC, neck NUMERIC,
  waist NUMERIC, hip NUMERIC, cuff_width NUMERIC,
  bottom_width NUMERIC, arm_hole NUMERIC,
  front_length NUMERIC, back_length NUMERIC,
  -- تفاصيل التصميم
  collar_type TEXT, pocket_style TEXT, pocket_count INTEGER DEFAULT 2,
  closure_type TEXT, closure_visible BOOLEAN DEFAULT true,
  cuff_style TEXT, slit_style TEXT,
  embroidery_style TEXT, embroidery_color TEXT,
  lining_type TEXT,
  notes TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX idx_measurements_customer ON measurements(customer_id);

-- =============================================
-- 5. SUPPLIERS (الموردين) — Premium
-- =============================================
CREATE TABLE suppliers (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  store_id UUID REFERENCES stores(id) ON DELETE CASCADE NOT NULL,
  name TEXT NOT NULL,
  contact_name TEXT,
  phone TEXT,
  email TEXT,
  address TEXT,
  notes TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX idx_suppliers_store ON suppliers(store_id);

-- =============================================
-- 6. FABRICS (الأقمشة)
-- =============================================
CREATE TABLE fabrics (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  store_id UUID REFERENCES stores(id) ON DELETE CASCADE NOT NULL,
  supplier_id UUID REFERENCES suppliers(id) ON DELETE SET NULL,
  name TEXT NOT NULL,
  fabric_type TEXT NOT NULL,
  color TEXT,
  sku TEXT,
  price_per_meter NUMERIC DEFAULT 0,
  meters_in_stock NUMERIC DEFAULT 0,
  min_stock_alert NUMERIC DEFAULT 10,
  is_active BOOLEAN DEFAULT true,
  notes TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX idx_fabrics_store ON fabrics(store_id);

-- =============================================
-- 7. FABRIC TRANSACTIONS (حركات المخزون)
-- =============================================
CREATE TABLE fabric_transactions (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  fabric_id UUID REFERENCES fabrics(id) ON DELETE CASCADE NOT NULL,
  store_id UUID REFERENCES stores(id) ON DELETE CASCADE NOT NULL,
  order_id UUID,
  transaction_type TEXT NOT NULL CHECK (transaction_type IN ('add', 'deduct', 'adjust', 'return')),
  meters NUMERIC NOT NULL,
  note TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- =============================================
-- 8. ORDERS (الطلبات)
-- =============================================
CREATE TABLE orders (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  store_id UUID REFERENCES stores(id) ON DELETE CASCADE NOT NULL,
  customer_id UUID REFERENCES customers(id) NOT NULL,
  order_number TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','confirmed','cutting','sewing','finishing','ready','delivered','cancelled')),
  items JSONB DEFAULT '[]'::JSONB NOT NULL,
  total_price NUMERIC DEFAULT 0,
  deposit_paid NUMERIC DEFAULT 0,
  delivery_date DATE,
  priority INTEGER DEFAULT 0,
  notes TEXT,
  created_by UUID,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE UNIQUE INDEX idx_orders_number ON orders(store_id, order_number);
CREATE INDEX idx_orders_store ON orders(store_id);
CREATE INDEX idx_orders_customer ON orders(customer_id);
CREATE INDEX idx_orders_status ON orders(store_id, status);

-- =============================================
-- 9. ORDER STATUS LOGS
-- =============================================
CREATE TABLE order_status_logs (
  id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
  order_id UUID REFERENCES orders(id) ON DELETE CASCADE NOT NULL,
  store_id UUID REFERENCES stores(id) ON DELETE CASCADE NOT NULL,
  from_status TEXT,
  to_status TEXT NOT NULL,
  note TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX idx_logs_order ON order_status_logs(order_id);

-- =============================================
-- TRIGGERS
-- =============================================
CREATE OR REPLACE FUNCTION auto_update_timestamp()
RETURNS TRIGGER AS $$
BEGIN NEW.updated_at = NOW(); RETURN NEW; END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER stores_ts BEFORE UPDATE ON stores FOR EACH ROW EXECUTE FUNCTION auto_update_timestamp();
CREATE TRIGGER customers_ts BEFORE UPDATE ON customers FOR EACH ROW EXECUTE FUNCTION auto_update_timestamp();
CREATE TRIGGER measurements_ts BEFORE UPDATE ON measurements FOR EACH ROW EXECUTE FUNCTION auto_update_timestamp();
CREATE TRIGGER fabrics_ts BEFORE UPDATE ON fabrics FOR EACH ROW EXECUTE FUNCTION auto_update_timestamp();
CREATE TRIGGER orders_ts BEFORE UPDATE ON orders FOR EACH ROW EXECUTE FUNCTION auto_update_timestamp();

-- =============================================
-- AUTO-CREATE STORE ON SIGNUP
-- =============================================
CREATE OR REPLACE FUNCTION on_user_signup()
RETURNS TRIGGER AS $$
DECLARE
  new_store_id UUID;
  shop TEXT;
  uname TEXT;
BEGIN
  shop := COALESCE(NEW.raw_user_meta_data->>'shop_name', 'محل جديد');
  uname := COALESCE(NEW.raw_user_meta_data->>'full_name', 'المالك');

  INSERT INTO stores (name, owner_id, plan)
  VALUES (shop, NEW.id, 'free')
  RETURNING id INTO new_store_id;

  INSERT INTO store_members (store_id, user_id, role, display_name)
  VALUES (new_store_id, NEW.id, 'owner', uname);

  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RAISE LOG 'on_user_signup failed: % %', SQLERRM, SQLSTATE;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION on_user_signup();

-- =============================================
-- ROW LEVEL SECURITY — بسيط ومباشر
-- =============================================
ALTER TABLE stores ENABLE ROW LEVEL SECURITY;
ALTER TABLE store_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE customers ENABLE ROW LEVEL SECURITY;
ALTER TABLE measurements ENABLE ROW LEVEL SECURITY;
ALTER TABLE suppliers ENABLE ROW LEVEL SECURITY;
ALTER TABLE fabrics ENABLE ROW LEVEL SECURITY;
ALTER TABLE fabric_transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE order_status_logs ENABLE ROW LEVEL SECURITY;

-- stores: المالك يشوف محله
CREATE POLICY "store_select" ON stores FOR SELECT USING (
  owner_id = auth.uid() OR id IN (SELECT store_id FROM store_members WHERE user_id = auth.uid())
);
CREATE POLICY "store_update" ON stores FOR UPDATE USING (owner_id = auth.uid());

-- store_members: المستخدم يشوف عضويته
CREATE POLICY "member_select" ON store_members FOR SELECT USING (user_id = auth.uid());
CREATE POLICY "member_insert" ON store_members FOR INSERT WITH CHECK (
  store_id IN (SELECT id FROM stores WHERE owner_id = auth.uid())
);

-- ماكرو بسيط: كل الجداول الباقية تُفلتر بـ store_id
-- العميل يشوف فقط بيانات محله

CREATE POLICY "customers_select" ON customers FOR SELECT USING (store_id IN (SELECT store_id FROM store_members WHERE user_id = auth.uid()));
CREATE POLICY "customers_insert" ON customers FOR INSERT WITH CHECK (store_id IN (SELECT store_id FROM store_members WHERE user_id = auth.uid()));
CREATE POLICY "customers_update" ON customers FOR UPDATE USING (store_id IN (SELECT store_id FROM store_members WHERE user_id = auth.uid()));
CREATE POLICY "customers_delete" ON customers FOR DELETE USING (store_id IN (SELECT store_id FROM store_members WHERE user_id = auth.uid()));

CREATE POLICY "measurements_select" ON measurements FOR SELECT USING (store_id IN (SELECT store_id FROM store_members WHERE user_id = auth.uid()));
CREATE POLICY "measurements_insert" ON measurements FOR INSERT WITH CHECK (store_id IN (SELECT store_id FROM store_members WHERE user_id = auth.uid()));
CREATE POLICY "measurements_update" ON measurements FOR UPDATE USING (store_id IN (SELECT store_id FROM store_members WHERE user_id = auth.uid()));
CREATE POLICY "measurements_delete" ON measurements FOR DELETE USING (store_id IN (SELECT store_id FROM store_members WHERE user_id = auth.uid()));

CREATE POLICY "suppliers_select" ON suppliers FOR SELECT USING (store_id IN (SELECT store_id FROM store_members WHERE user_id = auth.uid()));
CREATE POLICY "suppliers_insert" ON suppliers FOR INSERT WITH CHECK (store_id IN (SELECT store_id FROM store_members WHERE user_id = auth.uid()));
CREATE POLICY "suppliers_update" ON suppliers FOR UPDATE USING (store_id IN (SELECT store_id FROM store_members WHERE user_id = auth.uid()));
CREATE POLICY "suppliers_delete" ON suppliers FOR DELETE USING (store_id IN (SELECT store_id FROM store_members WHERE user_id = auth.uid()));

CREATE POLICY "fabrics_select" ON fabrics FOR SELECT USING (store_id IN (SELECT store_id FROM store_members WHERE user_id = auth.uid()));
CREATE POLICY "fabrics_insert" ON fabrics FOR INSERT WITH CHECK (store_id IN (SELECT store_id FROM store_members WHERE user_id = auth.uid()));
CREATE POLICY "fabrics_update" ON fabrics FOR UPDATE USING (store_id IN (SELECT store_id FROM store_members WHERE user_id = auth.uid()));
CREATE POLICY "fabrics_delete" ON fabrics FOR DELETE USING (store_id IN (SELECT store_id FROM store_members WHERE user_id = auth.uid()));

CREATE POLICY "ftx_select" ON fabric_transactions FOR SELECT USING (store_id IN (SELECT store_id FROM store_members WHERE user_id = auth.uid()));
CREATE POLICY "ftx_insert" ON fabric_transactions FOR INSERT WITH CHECK (store_id IN (SELECT store_id FROM store_members WHERE user_id = auth.uid()));

CREATE POLICY "orders_select" ON orders FOR SELECT USING (store_id IN (SELECT store_id FROM store_members WHERE user_id = auth.uid()));
CREATE POLICY "orders_insert" ON orders FOR INSERT WITH CHECK (store_id IN (SELECT store_id FROM store_members WHERE user_id = auth.uid()));
CREATE POLICY "orders_update" ON orders FOR UPDATE USING (store_id IN (SELECT store_id FROM store_members WHERE user_id = auth.uid()));

CREATE POLICY "logs_select" ON order_status_logs FOR SELECT USING (store_id IN (SELECT store_id FROM store_members WHERE user_id = auth.uid()));
CREATE POLICY "logs_insert" ON order_status_logs FOR INSERT WITH CHECK (store_id IN (SELECT store_id FROM store_members WHERE user_id = auth.uid()));
