// Dessine les icones du menu en masques 210x137 : node icones.js
const { chromium } = require('playwright')
const I = {
  radio: '<path d="M4 14v-4M8 17V7M12 20V4M16 17V7M20 14v-4"/>',
  media: '<path d="M9 18V6l11-2v12"/><circle cx="6.500" cy="18" r="2.500"/><circle cx="17.500" cy="16" r="2.500"/>',
  phone: '<path d="M21 16.500v3a2 2 0 0 1-2.200 2A18 18 0 0 1 2.500 5.200 2 2 0 0 1 4.500 3h3A1.500 1.500 0 0 1 9 4.300c.1 1 .4 2 .7 2.900a1.500 1.500 0 0 1-.4 1.600L8 10.100a14 14 0 0 0 5.900 5.900l1.300-1.300a1.500 1.500 0 0 1 1.600-.4c.9.300 1.900.600 2.900.700A1.500 1.500 0 0 1 21 16.500z"/>',
  map: '<path d="M9 4 3 6.500V20l6-2.500 6 2.500 6-2.500V4l-6 2.500zM9 4v13.500M15 6.500V20"/>',
  navi: '<path d="M12 3l7 17-7-4-7 4z"/>',
  setting: '<path d="M4 7h9M17 7h3M4 17h3M11 17h9"/><circle cx="15" cy="7" r="2"/><circle cx="9" cy="17" r="2"/>',
  smartphone: '<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5.500 11a6.500 6.500 0 0 0 13 0M12 17.500V21"/>',
  vehicle: '<path d="M3 16v-3l2-1 2-5h10l2 5 2 1v3zM5 12h14M6 16v2.500M18 16v2.500"/>'
}
;(async () => {
  const b = await chromium.launch()
  const p = await b.newPage({ viewport: { width: 210, height: 137 } })
  for (const [k, v] of Object.entries(I)) {
    await p.setContent(`<body style="margin:0;background:#000"><svg style="position:absolute;left:75px;top:18px" width="60" height="60" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="1.800" stroke-linecap="round" stroke-linejoin="round">${v}</svg>`)
    await p.screenshot({ path: `${__dirname}/icones/${k}.png` })
  }
  await b.close()
})()
