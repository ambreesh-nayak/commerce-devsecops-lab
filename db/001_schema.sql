CREATE TABLE IF NOT EXISTS releases (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    service varchar(80) NOT NULL CHECK (length(btrim(service)) > 0),
    version varchar(40) NOT NULL CHECK (length(btrim(version)) > 0),
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS products (
  id integer PRIMARY KEY, name text NOT NULL,
  price_cents integer NOT NULL CHECK (price_cents > 0),
  stock integer NOT NULL CHECK (stock >= 0)
);
CREATE TABLE IF NOT EXISTS orders (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, product_id integer NOT NULL REFERENCES products(id),
  quantity integer NOT NULL CHECK (quantity BETWEEN 1 AND 10), unit_price_cents integer NOT NULL CHECK (unit_price_cents > 0),
  created_at timestamptz NOT NULL DEFAULT now()
);
INSERT INTO products (id,name,price_cents,stock) VALUES
  (1,'Field Notes',850,200), (2,'Canvas Tote',1600,120), (3,'Desk Mat',2200,140)
ON CONFLICT (id) DO NOTHING;
