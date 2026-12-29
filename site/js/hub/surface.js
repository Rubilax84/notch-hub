/**
 * How the notch stands: closed, or open with a page. It knows neither what the pages hold nor how they look.
 * `isPinned` is an open hub that stays when the pointer goes; `cameByItself` a card nobody has asked for.
 */
export const closed = { page: null, isPinned: false, cameByItself: false };

const PAGES = new Set(['attention', 'overview', 'mac', 'limits', 'sessions', 'code', 'envai']);

/** `context`: whether a request is in front, and which page a click on the closed notch leads to. */
export function reduceSurface(surface, event, context) {
  const isOpen = surface.page !== null;
  switch (event.type) {
    case 'pointerRested':
      return isOpen ? surface : opened(context.hasRequest ? 'attention' : 'overview', false);
    case 'pointerLeft':
      return isOpen && !surface.isPinned && !surface.cameByItself ? closed : surface;
    case 'pressed':
      return isOpen ? { ...surface, isPinned: true } : opened(context.leadsTo ?? 'overview', true);
    case 'opens':
      if (!PAGES.has(event.page) || (event.page === 'attention' && !context.hasRequest)) return surface;
      return opened(event.page, true);
    case 'asks':
      if (event.isShown === 'byItself') return { page: 'attention', isPinned: false, cameByItself: true };
      if (event.isShown === 'asWished') return opened('attention', true);
      return surface;
    case 'goesBack':
      return isOpen && surface.page !== 'overview' && surface.page !== 'attention' ? { ...surface, page: 'overview' } : surface;
    case 'escaped':
      if (!isOpen) return surface;
      return surface.page === 'overview' || surface.page === 'attention' ? closed : { ...surface, page: 'overview' };
    case 'answers':
    case 'settles':
      return surface.page === 'attention' ? closed : surface;
    case 'pressedElsewhere':
    case 'readOn':
      return isOpen ? closed : surface;
    default:
      return surface;
  }
}

const opened = (page, isPinned) => ({ page, isPinned, cameByItself: false });
