# Second Brain as a connector: Muse (Meta glasses), Claude and other assistants

The brain is a remote **MCP server** (brain ≥ 0.30). Any assistant that accepts a custom MCP connector —
Meta's Muse, Claude, and others — can use it:

| Tool | Needs | Say something like |
|---|---|---|
| What's on my day (`get_day`) | — | "What's on my day?" · "What do I have tomorrow?" |
| Open to-dos (`list_todos`) | — | "What's on my to-do list?" |
| Tell Second Brain (`capture`) | Make changes | "Tell Second Brain to remind me to call the plumber tomorrow at 9" |
| Add to a list (`add_to_list`) | Make changes | "Add eggs and bread to Groceries" |
| Tick off a to-do (`complete_todo`) | Make changes | "Mark the dry cleaning done" |
| Ask Second Brain (`ask`) | Ask & people | "What ring size does my wife wear?" |
| About a person (`about_person`) | Ask & people | "When's Mom's birthday?" · "What did I promise Nick?" |

What you capture is handled like a note you typed in the app: the same rules, and unsure things wait in
To Review.

## Set it up

1. **Turn it on.** iPhone/iPad: Settings → Assistants & Glasses → *Let Assistants Use Second Brain*
   (or the web dashboard: Settings → Assistants & glasses). Choose what it may do.
2. **Make only the connector reachable from the internet.** Muse connects from Meta's cloud, not from
   your tailnet. On the computer running the brain (where Tailscale is), once:

   ```
   tailscale funnel --bg --https=8443 --set-path=/mcp http://127.0.0.1:8080/mcp
   ```

   That publishes **only** `/mcp/…` on port 8443. The dashboard and everything else stay on your
   tailnet (port 443 isn't funneled). Use the brain's port if it isn't 8080. Funnel must be allowed for
   your tailnet (Tailscale admin console → Access controls → `funnel` node attribute; Tailscale prompts
   with a link the first time).

   Check it from a phone on cellular (not on Tailscale): the private address should answer
   `{"error":"unknown connector"}` to a GET without the right token and `405` with it.
3. **Copy the private address** (Settings → Assistants & Glasses → Copy Address). It looks like
   `https://brain.your-tailnet.ts.net:8443/mcp/<token>`. The token *is* the key — keep it private;
   "New Private Address" replaces it.
4. **Add it to your assistant.**
   - **Muse** (Meta AI app / web): Settings → Connectors → Add custom connector, paste the address,
     no sign-in. If your Muse only adds connectors from chat, say: "Add a custom connector called
     Second Brain. Its MCP server is <address>, streamable HTTP, no auth."
   - **Claude**: Settings → Connectors → Add custom connector → paste the address.
5. Try it in the Muse app first ("What's on my day in Second Brain?"), then on the glasses.

## Good to know
- **Glasses:** Muse is in beta on Ray-Ban/Oakley Meta glasses; whether custom connectors work *by
  voice on the glasses* depends on Meta's rollout. If it works in the Muse app but not on the glasses,
  that's Meta's side.
- **Privacy:** what an assistant asks and gets back goes through that assistant's servers (Meta for
  Muse). Turn off *Ask & people* to keep saved details and people out of it.
- **Last used** (Settings → Assistants & Glasses) shows when and how often it was used.
- Protocol: MCP Streamable HTTP, stateless, JSON answers (`POST /mcp/<token>`, or `POST /mcp` with
  `Authorization: Bearer <token>`); `GET` → 405; versions 2024-11-05 … 2025-11-25.
