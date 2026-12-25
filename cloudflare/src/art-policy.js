export const artPolicy = "Never depict hate symbols, swastikas, Nazi, fascist, racist or supremacist imagery, even crossed out, partial, stylized or historical. No flags, insignia, propaganda, salutes or political emblems. Use a neutral everyday object or landscape with no markings instead.";

export function blockedScene(scene) {
  const text = scene.normalize("NFKD").replace(/[\p{M}\p{Cf}]/gu, "").toLowerCase();
  return /[卐卍]|swastik|svastik|svastic|hakenkreuz|hooked cross|black sun|sonnenrad|ss (runes|bolts)|wolfsangel|fasces|fascis|nazis?\b|supremacis|ku klux|kkk\b|confederate flag|hate symbol/.test(text);
}
