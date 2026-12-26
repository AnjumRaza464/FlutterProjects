/**
 * Removes the Markdown the model sometimes writes although it is told not to.
 * The app shows answers as plain text, so the marks would appear as they are.
 */
export function plainText(reply: string): string {
  return reply
    .replace(/^[ \t]*#{1,6}[ \t]+/gm, "")
    .replace(/^([ \t]*)\*[ \t]+/gm, "$1• ")
    .replace(/\*\*/g, "")
    .trim();
}
