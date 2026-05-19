-- LAJO Motorcycle Rental Platform - Supabase Schema
-- Deploy this in Supabase SQL Editor

-- ============================================================================
-- USER ROLES & PROFILES
-- ============================================================================

CREATE TYPE user_role AS ENUM ('tourist', 'rider', 'vendor', 'operator');
CREATE TYPE approval_status AS ENUM ('pending', 'approved', 'rejected');

CREATE TABLE IF NOT EXISTS user_profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name TEXT NOT NULL,
  phone TEXT,
  email TEXT,
  role user_role NOT NULL DEFAULT 'tourist',
  avatar_url TEXT,
  vendor_id UUID REFERENCES user_profiles(id),
  approval_status approval_status DEFAULT 'approved',
  rewards_points INTEGER DEFAULT 0,
  referral_code TEXT UNIQUE,
  referred_by UUID REFERENCES user_profiles(id),
  total_spent_rm INTEGER DEFAULT 0,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  CONSTRAINT valid_vendor_role CHECK (role != 'vendor' OR vendor_id IS NULL)
);

CREATE INDEX idx_user_profiles_role ON user_profiles(role);
CREATE INDEX idx_user_profiles_referral_code ON user_profiles(referral_code);

-- ============================================================================
-- MOTORCYCLES & INVENTORY
-- ============================================================================

CREATE TYPE motor_status AS ENUM ('available', 'rented', 'maintenance', 'retired');

CREATE TABLE IF NOT EXISTS motors (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  model TEXT NOT NULL,
  plate TEXT NOT NULL UNIQUE,
  price_per_day_rm INTEGER NOT NULL,
  stock INTEGER NOT NULL DEFAULT 1,
  vendor_id UUID NOT NULL REFERENCES user_profiles(id) ON DELETE CASCADE,
  status motor_status DEFAULT 'available',
  description TEXT,
  image_url TEXT,
  features JSONB DEFAULT '[]',
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE INDEX idx_motors_vendor_id ON motors(vendor_id);
CREATE INDEX idx_motors_status ON motors(status);
CREATE INDEX idx_motors_plate ON motors(plate);

-- ============================================================================
-- BOOKINGS & ORDERS
-- ============================================================================

CREATE TYPE pickup_method AS ENUM ('self', 'delivery');
CREATE TYPE payment_method AS ENUM ('cash', 'qr_code', 'fpx', 'card');
CREATE TYPE payment_status AS ENUM ('pending', 'completed', 'failed', 'refunded');
CREATE TYPE booking_status AS ENUM (
  'pending',
  'waiting_pickup',
  'active',
  'overdue',
  'returned',
  'completed',
  'cancelled'
);

CREATE TABLE IF NOT EXISTS bookings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_ref TEXT NOT NULL UNIQUE,
  tourist_id UUID REFERENCES user_profiles(id) ON DELETE SET NULL,
  guest_name TEXT,
  guest_whatsapp TEXT,
  total_amount_rm INTEGER NOT NULL,
  deposit_rm INTEGER NOT NULL DEFAULT 50,
  delivery_fee_rm INTEGER DEFAULT 0,
  delivery_address TEXT,
  pickup_method pickup_method NOT NULL,
  payment_method payment_method NOT NULL,
  payment_status payment_status DEFAULT 'pending',
  booking_status booking_status DEFAULT 'pending',
  qr_code_data TEXT,
  qr_code_image_url TEXT,
  notes TEXT,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  completed_at TIMESTAMP WITH TIME ZONE
);

CREATE INDEX idx_bookings_tourist_id ON bookings(tourist_id);
CREATE INDEX idx_bookings_booking_ref ON bookings(booking_ref);
CREATE INDEX idx_bookings_status ON bookings(booking_status);
CREATE INDEX idx_bookings_created_at ON bookings(created_at DESC);

-- ============================================================================
-- BOOKING ITEMS (Per Motor in Booking)
-- ============================================================================

CREATE TABLE IF NOT EXISTS booking_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id UUID NOT NULL REFERENCES bookings(id) ON DELETE CASCADE,
  motor_id UUID NOT NULL REFERENCES motors(id) ON DELETE RESTRICT,
  rental_start TIMESTAMP WITH TIME ZONE NOT NULL,
  rental_end TIMESTAMP WITH TIME ZONE NOT NULL,
  duration_hours INTEGER NOT NULL,
  rental_price_rm INTEGER NOT NULL,
  license_image_url TEXT,
  license_verified BOOLEAN DEFAULT FALSE,
  license_extracted_data JSONB,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE INDEX idx_booking_items_booking_id ON booking_items(booking_id);
CREATE INDEX idx_booking_items_motor_id ON booking_items(motor_id);

-- ============================================================================
-- DELIVERY JOBS (For Rider App)
-- ============================================================================

CREATE TYPE job_type AS ENUM ('delivery_to_tourist', 'pickup_from_tourist');
CREATE TYPE job_status AS ENUM ('pending', 'assigned', 'picked_up', 'in_transit', 'delivered', 'completed', 'cancelled');

CREATE TABLE IF NOT EXISTS delivery_jobs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id UUID NOT NULL REFERENCES bookings(id) ON DELETE CASCADE,
  job_type job_type NOT NULL,
  rider_id UUID REFERENCES user_profiles(id) ON DELETE SET NULL,
  status job_status DEFAULT 'pending',
  pickup_location TEXT NOT NULL,
  dropoff_location TEXT NOT NULL,
  pickup_coordinates JSONB,
  dropoff_coordinates JSONB,
  proof_image_urls TEXT[] DEFAULT ARRAY[]::TEXT[],
  signature_image_url TEXT,
  rider_notes TEXT,
  earnings_rm INTEGER,
  assigned_at TIMESTAMP WITH TIME ZONE,
  picked_up_at TIMESTAMP WITH TIME ZONE,
  completed_at TIMESTAMP WITH TIME ZONE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE INDEX idx_delivery_jobs_rider_id ON delivery_jobs(rider_id);
CREATE INDEX idx_delivery_jobs_status ON delivery_jobs(status);
CREATE INDEX idx_delivery_jobs_booking_id ON delivery_jobs(booking_id);

-- ============================================================================
-- PAYMENTS & TRANSACTIONS
-- ============================================================================

CREATE TYPE payment_gateway AS ENUM ('billplz', 'cash', 'qr_code');

CREATE TABLE IF NOT EXISTS payments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id UUID NOT NULL REFERENCES bookings(id) ON DELETE CASCADE,
  amount_rm INTEGER NOT NULL,
  payment_method payment_method NOT NULL,
  payment_gateway payment_gateway,
  gateway_transaction_id TEXT UNIQUE,
  gateway_response JSONB,
  status payment_status DEFAULT 'pending',
  paid_at TIMESTAMP WITH TIME ZONE,
  refund_amount_rm INTEGER DEFAULT 0,
  refund_reason TEXT,
  refunded_at TIMESTAMP WITH TIME ZONE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE INDEX idx_payments_booking_id ON payments(booking_id);
CREATE INDEX idx_payments_status ON payments(status);

-- ============================================================================
-- LICENSE VERIFICATIONS LOG
-- ============================================================================

CREATE TYPE license_status AS ENUM ('pending', 'verified', 'rejected', 'manual_override');

CREATE TABLE IF NOT EXISTS license_verifications (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_item_id UUID NOT NULL REFERENCES booking_items(id) ON DELETE CASCADE,
  image_url TEXT NOT NULL,
  ai_verified BOOLEAN DEFAULT FALSE,
  ai_confidence FLOAT,
  extracted_license_number TEXT,
  extracted_name TEXT,
  extracted_expiry_date DATE,
  operator_verified BOOLEAN DEFAULT FALSE,
  operator_id UUID REFERENCES user_profiles(id),
  operator_notes TEXT,
  status license_status DEFAULT 'pending',
  verified_at TIMESTAMP WITH TIME ZONE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE INDEX idx_license_verifications_booking_item_id ON license_verifications(booking_item_id);
CREATE INDEX idx_license_verifications_status ON license_verifications(status);

-- ============================================================================
-- REWARDS & LOYALTY
-- ============================================================================

CREATE TYPE reward_type AS ENUM ('purchase', 'referral', 'redeem', 'refund');

CREATE TABLE IF NOT EXISTS reward_transactions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES user_profiles(id) ON DELETE CASCADE,
  booking_id UUID REFERENCES bookings(id) ON DELETE SET NULL,
  transaction_type reward_type NOT NULL,
  points_change INTEGER NOT NULL,
  description TEXT,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE INDEX idx_reward_transactions_user_id ON reward_transactions(user_id);

CREATE TABLE IF NOT EXISTS referral_redemptions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  referrer_id UUID NOT NULL REFERENCES user_profiles(id) ON DELETE CASCADE,
  referred_user_id UUID NOT NULL REFERENCES user_profiles(id) ON DELETE CASCADE,
  points_earned INTEGER DEFAULT 50,
  redeemed BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  redeemed_at TIMESTAMP WITH TIME ZONE
);

CREATE INDEX idx_referral_redemptions_referrer_id ON referral_redemptions(referrer_id);

-- ============================================================================
-- NOTIFICATIONS LOG
-- ============================================================================

CREATE TYPE notification_type AS ENUM (
  'booking_confirmed',
  'rider_assigned',
  'rider_arriving',
  'delivery_completed',
  'return_reminder',
  'deposit_refunded',
  'payment_received'
);

CREATE TABLE IF NOT EXISTS notifications_log (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES user_profiles(id) ON DELETE CASCADE,
  booking_id UUID REFERENCES bookings(id) ON DELETE SET NULL,
  delivery_job_id UUID REFERENCES delivery_jobs(id) ON DELETE SET NULL,
  notification_type notification_type NOT NULL,
  title TEXT NOT NULL,
  message TEXT NOT NULL,
  whatsapp_sent BOOLEAN DEFAULT FALSE,
  push_sent BOOLEAN DEFAULT FALSE,
  read BOOLEAN DEFAULT FALSE,
  sent_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  read_at TIMESTAMP WITH TIME ZONE
);

CREATE INDEX idx_notifications_user_id ON notifications_log(user_id);
CREATE INDEX idx_notifications_sent_at ON notifications_log(sent_at DESC);

-- ============================================================================
-- VENDOR COMMISSION & REVENUE
-- ============================================================================

CREATE TABLE IF NOT EXISTS vendor_revenue (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  vendor_id UUID NOT NULL REFERENCES user_profiles(id) ON DELETE CASCADE,
  booking_id UUID NOT NULL REFERENCES bookings(id) ON DELETE CASCADE,
  rental_revenue_rm INTEGER NOT NULL,
  commission_rate_percent FLOAT DEFAULT 15,
  commission_amount_rm INTEGER NOT NULL,
  net_revenue_rm INTEGER NOT NULL,
  payout_status approval_status DEFAULT 'pending',
  paid_at TIMESTAMP WITH TIME ZONE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE INDEX idx_vendor_revenue_vendor_id ON vendor_revenue(vendor_id);
CREATE INDEX idx_vendor_revenue_payout_status ON vendor_revenue(payout_status);

-- ============================================================================
-- RIDER EARNINGS & PAYOUTS
-- ============================================================================

CREATE TYPE payout_status_type AS ENUM ('pending', 'approved', 'paid', 'rejected');

CREATE TABLE IF NOT EXISTS rider_earnings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  rider_id UUID NOT NULL REFERENCES user_profiles(id) ON DELETE CASCADE,
  delivery_job_id UUID NOT NULL REFERENCES delivery_jobs(id) ON DELETE CASCADE,
  earnings_rm INTEGER NOT NULL,
  status payout_status_type DEFAULT 'pending',
  paid_at TIMESTAMP WITH TIME ZONE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE INDEX idx_rider_earnings_rider_id ON rider_earnings(rider_id);
CREATE INDEX idx_rider_earnings_status ON rider_earnings(status);

-- ============================================================================
-- DAMAGE REPORTS & REFUNDS
-- ============================================================================

CREATE TABLE IF NOT EXISTS damage_reports (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  booking_id UUID NOT NULL REFERENCES bookings(id) ON DELETE CASCADE,
  motor_id UUID NOT NULL REFERENCES motors(id),
  reported_by_id UUID NOT NULL REFERENCES user_profiles(id),
  damage_description TEXT NOT NULL,
  damage_images TEXT[] DEFAULT ARRAY[]::TEXT[],
  damage_cost_rm INTEGER NOT NULL,
  refund_amount_deducted_rm INTEGER NOT NULL,
  status approval_status DEFAULT 'pending',
  approved_by_id UUID REFERENCES user_profiles(id),
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  approved_at TIMESTAMP WITH TIME ZONE
);

CREATE INDEX idx_damage_reports_booking_id ON damage_reports(booking_id);
CREATE INDEX idx_damage_reports_status ON damage_reports(status);

-- ============================================================================
-- AUDIT LOG
-- ============================================================================

CREATE TABLE IF NOT EXISTS audit_log (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES user_profiles(id),
  action TEXT NOT NULL,
  resource_type TEXT NOT NULL,
  resource_id TEXT,
  old_values JSONB,
  new_values JSONB,
  ip_address INET,
  user_agent TEXT,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE INDEX idx_audit_log_user_id ON audit_log(user_id);
CREATE INDEX idx_audit_log_created_at ON audit_log(created_at DESC);

-- ============================================================================
-- FUNCTIONS & TRIGGERS
-- ============================================================================

-- Function to generate booking reference
CREATE OR REPLACE FUNCTION generate_booking_ref()
RETURNS TEXT AS $$
DECLARE
  prefix TEXT := 'LAJO';
  random_part TEXT := UPPER(SUBSTRING(MD5(RANDOM()::TEXT || NOW()::TEXT) FROM 1 FOR 6));
BEGIN
  RETURN prefix || '-' || random_part;
END;
$$ LANGUAGE plpgsql;

-- Trigger for updated_at timestamp
CREATE OR REPLACE FUNCTION update_timestamp()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_user_profiles_updated_at BEFORE UPDATE ON user_profiles
FOR EACH ROW EXECUTE FUNCTION update_timestamp();

CREATE TRIGGER trg_motors_updated_at BEFORE UPDATE ON motors
FOR EACH ROW EXECUTE FUNCTION update_timestamp();

CREATE TRIGGER trg_bookings_updated_at BEFORE UPDATE ON bookings
FOR EACH ROW EXECUTE FUNCTION update_timestamp();

CREATE TRIGGER trg_delivery_jobs_updated_at BEFORE UPDATE ON delivery_jobs
FOR EACH ROW EXECUTE FUNCTION update_timestamp();

-- ============================================================================
-- INDEXES FOR PERFORMANCE
-- ============================================================================

CREATE INDEX idx_bookings_payment_status ON bookings(payment_status);
CREATE INDEX idx_booking_items_rental_dates ON booking_items(rental_start, rental_end);
CREATE INDEX idx_delivery_jobs_created_at ON delivery_jobs(created_at DESC);
CREATE INDEX idx_motors_vendor_status ON motors(vendor_id, status);