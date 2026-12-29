const LINK = 'https://notch.layerflow3d.com/';

/** On a phone: the link to one's own Mac, by the phone's own sheet, or onto the clipboard. Else the link writes a letter, as it does without a script. */
export function offerLink(page) {
  const said = page.querySelector('[data-share-said]');
  page.querySelectorAll('[data-share]').forEach((link) => link.addEventListener('click', async (event) => {
    if (!navigator.share && !navigator.clipboard) return;
    event.preventDefault();
    try {
      if (navigator.share) await navigator.share({ title: 'Notch Hub', url: LINK });
      else {
        await navigator.clipboard.writeText(LINK);
        said.textContent = 'The link is copied. Open it on your Mac.';
      }
    } catch (error) {
      if (error.name !== 'AbortError') location.href = link.href; // sent off by the phone: the letter is left
    }
  }));
}
