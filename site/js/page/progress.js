/** The bar that is as wide as the page moves the line in the notch: the script of the example, played by the visitor. */
export function playProgress({ section, send }) {
  const input = section.querySelector('input'), text = section.querySelector('[data-progress-text]');
  const show = () => {
    input.style.setProperty('--share', `calc(${input.value}% + ${(50 - input.value) / 100} * clamp(2.75rem, 4vw, 4rem))`);
    text.textContent = (input.value / 100).toFixed(2);
    send({ type: 'shows', program: { title: 'Backup', from: 'backup', progress: input.value / 100 } });
  };
  input.addEventListener('input', show);
  return show;
}
