export async function triggerRoutine(token, routineId, fetchImpl = fetch) {
  let response;
  try {
    response = await fetchImpl("https://api-v3.voicemonkey.io/trigger", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ device: routineId }),
    });
  } catch {
    return "Could not reach Voice Monkey";
  }
  let payload = null;
  try {
    payload = await response.json();
  } catch {
    payload = null;
  }
  if (response.status === 200 && payload?.success === true) {
    return "Sent to Alexa";
  }
  if (response.status === 401) return "API token was rejected";
  if (response.status === 404) return "Routine no longer exists (reopen the menu to refresh)";
  if (response.status === 429 && payload?.error === "MONTHLY_QUOTA_EXCEEDED") {
    return "Monthly Voice Monkey quota is used up";
  }
  if (response.status === 429) return "Too many requests; try again in a moment";
  if (response.status === 500) return "Alexa did not accept the trigger";
  return "Could not reach Voice Monkey";
}
