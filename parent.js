import { copy, createIssuer, issue, link, read, readReceipt, withLock, write } from "./credits.js";

const $ = id => document.getElementById(id);
const storageKey = "fakemon.parent.v1";
const load = () => read(storageKey, { issuer: null, grants: [] });

function render() {
  const data = load();
  $("pair-output").hidden = !data.issuer;
  $("setup").hidden = !!data.issuer;
  $("issue").disabled = !data.issuer;
  if (data.issuer) $("pair-url").value = link("pair", data.issuer.publicKey);
  $("issued-total").textContent = data.grants.reduce((sum, grant) => sum + grant.amount, 0) + " credits issued from this browser.";
  $("issued-ledger").replaceChildren(...data.grants.slice().reverse().map(grant => {
    const item = document.createElement("li");
    const copyButton = document.createElement("button");
    copyButton.type = "button";
    copyButton.className = "outline";
    copyButton.textContent = "Show link";
    copyButton.addEventListener("click", () => showGrant(grant));
    item.append(grant.source + " · " + grant.amount, copyButton);
    return item;
  }));
}

function showGrant(grant) {
  $("issue-output").hidden = false;
  $("reward-url").value = link("grant", grant.code);
  $("reward-url").focus();
}

$("setup").addEventListener("click", async () => {
  $("setup").disabled = true;
  try {
    await withLock("parent", async () => {
      const data = load();
      if (!data.issuer) write(storageKey, { ...data, issuer: await createIssuer() });
    });
    render();
    $("pair-status").textContent = "Pairing link ready.";
    $("pair-url").focus();
  } catch {
    $("pair-status").textContent = "Couldn’t save a parent key. Use this page over HTTPS in a browser that keeps site data.";
  } finally {
    $("setup").disabled = false;
  }
});

$("receipt").addEventListener("input", () => {
  const value = $("receipt").value;
  $("source").disabled = !!value.trim();
  if (!value.trim()) {
    $("receipt-info").textContent = "";
    return;
  }
  $("source").value = "Maths";
  try {
    const receipt = readReceipt(value);
    $("receipt-info").textContent = receipt.equation + " · " + (receipt.source === "daily" ? "Daily challenge" : "Practice");
  } catch (error) {
    $("receipt-info").textContent = error.message;
  }
});

$("issue-form").addEventListener("submit", async event => {
  event.preventDefault();
  $("issue").disabled = true;
  $("issue-output").hidden = true;
  $("issue-status").textContent = "";
  const receiptText = $("receipt").value;
  const amount = $("amount").valueAsNumber;
  try {
    const receipt = receiptText.trim() ? readReceipt(receiptText) : null;
    const source = receipt ? "Maths" : $("source").value;
    const grant = await withLock("parent", async () => {
      const data = load();
      if (!data.issuer) throw new Error("Create a pairing link first.");
      if (receipt && data.grants.some(grant => grant.receiptId === receipt.id)) {
        throw new Error("You already approved this sum. Its link is in Credits issued.");
      }
      const details = { id: crypto.randomUUID(), source, amount };
      const code = await issue(data.issuer.privateKey, details);
      const grant = { ...details, code, receiptId: receipt?.id };
      data.grants.push(grant);
      write(storageKey, data);
      return grant;
    });
    $("receipt").value = "";
    $("receipt").dispatchEvent(new Event("input"));
    render();
    showGrant(grant);
    $("issue-status").textContent = "Reward link ready.";
  } catch (error) {
    $("issue-status").textContent = error.message;
  } finally {
    $("issue").disabled = !load().issuer;
  }
});

$("copy-pair").addEventListener("click", () => copy($("pair-url"), $("pair-status")));
$("copy-reward").addEventListener("click", () => copy($("reward-url"), $("issue-status")));
render();
