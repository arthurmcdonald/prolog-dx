async function checkApi(): Promise<string> {
  const res = await fetch("/api/health");
  if (!res.ok) {
    throw new Error(`HTTP ${res.status}`);
  }
  const body: unknown = await res.json();
  if (typeof body === "object" && body !== null && "status" in body) {
    return `API status: ${String((body as { status: unknown }).status)}`;
  }
  throw new Error("unexpected response");
}

const statusEl = document.getElementById("status");

if (statusEl) {
  checkApi()
    .then((text) => {
      statusEl.textContent = text;
    })
    .catch((err: unknown) => {
      statusEl.textContent = `API unreachable (${String(err)})`;
    });
}

export {};
