import {useEffect, useState} from "react";
import {createRoot} from "react-dom/client";
import "../style.css";
type Product = {id: number; name: string; price_cents: number; stock: number};
function Store() {
  const [list, setList] = useState<Product[]>([]);
  const [status, setStatus] = useState("Loading catalog…");
  const [busy, setBusy] = useState(false);
  async function refresh() {
    const res = await fetch("/api/catalog");
    if (!res.ok) throw Error("Catalog is unavailable");
    setList(await res.json() as Product[]);
  }
  useEffect(() => { refresh().then(() => setStatus("")).catch((err: Error) => setStatus(err.message)); }, []);
  async function order(id: number) {
    setBusy(true);
    try {
      const res = await fetch("/api/orders", {method:"POST",headers:{"Content-Type":"application/json"},
        body:JSON.stringify({product_id:id,quantity:1})});
      if (res.status === 409) throw Error("Not enough stock");
      if (!res.ok) throw Error("Could not place demo order");
      const data = await res.json() as {id:number};
      await refresh();
      setStatus("Demo order #" + data.id + " placed.");
    } catch (err) {
      setStatus(err instanceof Error ? err.message : "Order unavailable");
    } finally { setBusy(false); }
  }
  return <main><p className="eyebrow">THREE-TIER DEVSECOPS LAB</p><h1>Atlas Market</h1>
    <p>Browse the demo catalog, place an order and watch inventory update.</p>
    <p id="status" role="status">{status}</p><h2>Demo catalog</h2><ul>{list.map(p =>
      <li key={p.id}><strong>{p.name}</strong> · ${(p.price_cents / 100).toFixed(2)} · {p.stock} in stock{" "}
        <button disabled={busy || p.stock === 0} onClick={() => void order(p.id)}>Order one</button></li>)}</ul>
    <p>No payment or customer details are collected.</p></main>;
}
createRoot(document.getElementById("root")!).render(<Store/>);
