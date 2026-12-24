import { createRemoteJWKSet, jwtVerify } from "jose";

const JWKS = createRemoteJWKSet(
  new URL("https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com")
);

const OUT_OF_SCOPE_MSG =
  "Ye shayad ab alag sawal pooch rahe hain, kripya app loan se related sawal poochein—jaise mera total kitna rupya dena hai, kitna byaaj hua.";

const WRITE_BLOCK_MSG =
  "Aawaj se hisaab badalne ki suvidha band hai. Kisi badlav ke liye maalik se sampark karein.";

function extractNumbers(str) {
  return (str.match(/\d[\d,]*/g) || []).map((n) => n.replace(/,/g, ""));
}

function isReplyGrounded(replyText, allowedNumbers) {
  const nums = extractNumbers(replyText);
  return nums.every((n) => allowedNumbers.has(n));
}

function arrayBufferToBase64(buffer) {
  const bytes = new Uint8Array(buffer);
  const chunkSize = 0x8000;
  let binary = "";
  for (let i = 0; i < bytes.length; i += chunkSize) {
    binary += String.fromCharCode(...bytes.subarray(i, i + chunkSize));
  }
  return btoa(binary);
}

export default {
  async fetch(request, env) {
    if (request.method === "OPTIONS") {
      return new Response(null, {
        status: 204,
        headers: {
          "Access-Control-Allow-Origin": "*",
          "Access-Control-Allow-Methods": "POST, OPTIONS",
          "Access-Control-Allow-Headers": "Authorization, Content-Type",
        },
      });
    }

    if (request.method !== "POST") {
      return new Response("Method Not Allowed", { status: 405 });
    }

    // 1. Verify Firebase ID token
    const authHeader = request.headers.get("Authorization") || "";
    const token = authHeader.startsWith("Bearer ") ? authHeader.slice(7) : "";
    if (!token) {
      return Response.json({ error: "Unauthorized" }, { status: 401 });
    }

    let uid;
    try {
      const { payload } = await jwtVerify(token, JWKS, {
        issuer: `https://securetoken.google.com/${env.FIREBASE_PROJECT_ID}`,
        audience: env.FIREBASE_PROJECT_ID,
      });
      uid = payload.sub;
    } catch {
      return Response.json({ error: "Invalid token" }, { status: 401 });
    }

    let body;
    try {
      body = await request.json();
    } catch {
      return Response.json({ error: "Invalid JSON body" }, { status: 400 });
    }

    const question = String(body?.question || "").trim();
    const loanSummary = body?.loanSummary;

    if (!question || !loanSummary) {
      return Response.json({ error: "Missing question or loanSummary" }, { status: 400 });
    }

    // 2. Block write/mutation requests immediately
    if (/(jama kar|add|update|delete|edit|kam kar|maaf|change|entry)/i.test(question)) {
      return Response.json({
        replyText: WRITE_BLOCK_MSG,
        audioBase64: null,
      });
    }

    // 3. Collect allowed numbers from read-only loanSummary
    const allowedNumbers = new Set(extractNumbers(JSON.stringify(loanSummary)));

    // 4. Gemini call (strict read-only + language match)
    const geminiRes = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${env.GEMINI_API_KEY}`,
      {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          contents: [
            {
              role: "user",
              parts: [
                {
                  text: JSON.stringify({
                    uid,
                    question,
                    readOnlyLoans: loanSummary,
                  }),
                },
              ],
            },
          ],
          systemInstruction: {
            parts: [
              {
                text:
                  "Tum BahiSaathi ke sirf Customer read-only voice assistant ho. " +
                  "Sirf readOnlyLoans ke numbers/dates use karo; koi calculation, edit, ya andaza mat lagao. " +
                  "Customer ki bhasha me short aur clear jawab do. " +
                  `Agar sawal loan/byaaj/jama se bahar ho to sirf ye bolo: "${OUT_OF_SCOPE_MSG}"`,
              },
            ],
          },
          generationConfig: {
            temperature: 0.2,
            maxOutputTokens: 160,
          },
        }),
      }
    );

    if (!geminiRes.ok) {
      return Response.json({
        replyText: "Abhi voice jawab nahi mil paaya, kripya thodi der baad try karein.",
        audioBase64: null,
      });
    }

    const geminiJson = await geminiRes.json();
    let replyText =
      geminiJson?.candidates?.[0]?.content?.parts?.[0]?.text?.trim() || OUT_OF_SCOPE_MSG;

    // 5. Grounding guard on numbers
    if (!isReplyGrounded(replyText, allowedNumbers) && replyText !== OUT_OF_SCOPE_MSG) {
      replyText =
        "Maaf kijiye, exact hisaab ke liye kripya screen par apna khata dekhein ya maalik se sampark karein.";
    }

    // 6. Optional natural TTS hook
    let audioBase64 = null;
    if (env.TTS_ENDPOINT && env.TTS_API_KEY) {
      const ttsRes = await fetch(env.TTS_ENDPOINT, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${env.TTS_API_KEY}`,
        },
        body: JSON.stringify({ text: replyText, language: "hi-IN" }),
      });
      if (ttsRes.ok) {
        const buf = await ttsRes.arrayBuffer();
        audioBase64 = arrayBufferToBase64(buf);
      }
    }

    return Response.json({ replyText, audioBase64 });
  },
};
