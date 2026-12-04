// ─────────────────────────────────────────────────────────────
//  🎄 Sleigh List configuration
// ─────────────────────────────────────────────────────────────

// CAPSTONE 2: paste your API Gateway invoke URL between the quotes,
// e.g. "https://abc123.execute-api.us-west-2.amazonaws.com/prod/gifts"
// While this is empty, the app uses the built-in sample gifts below.
export const API_URL = "https://ak95rja4wb.execute-api.us-west-2.amazonaws.com/prod/gifts";

// The banner shown at the top of the page. Change it, push it,
// and watch your pipeline deliver it (Capstone 2).
export const BANNER = "Ho ho ho! The sleigh leaves at midnight, and we completed Mission 2!";

// Your team name (shown in the header).
export const TEAM = "Team Dasher";

// Used only when API_URL is empty.
export const SAMPLE_GIFTS = [
  { id: 1, gift: "Wooden train set", for: "Mateo", loaded: true },
  { id: 2, gift: "Telescope", for: "Aiko", loaded: false },
  { id: 3, gift: "Box of 64 crayons", for: "Priya", loaded: false },
  { id: 4, gift: "Red bicycle", for: "Kwame", loaded: false },
];
