// Solo para compilar sin internet: devuelve un @font-face mínimo para cualquier URL de Google Fonts.
module.exports = new Proxy({}, { get: (_, url) => `@font-face { font-family: 'Mock'; font-style: normal; font-weight: 400; src: url(https://fonts.gstatic.com/s/mock.woff2) format('woff2'); }` });
