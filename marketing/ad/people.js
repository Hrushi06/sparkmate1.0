// Illustrated portraits shared by ad.html and cover_3x4.html.
// Real photos in ./photos/<name>.jpg (consented models only) sit on top and replace them automatically.
/* ================= illustrated portraits (fallback when ./photos/<name>.jpg is absent) ================= */
const SVG = (inner, bg1, bg2) => `<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 400 520'><defs><linearGradient id='b' x1='0' y1='0' x2='.3' y2='1'><stop offset='0' stop-color='${bg1}'/><stop offset='1' stop-color='${bg2}'/></linearGradient><radialGradient id='l' cx='.28' cy='.2' r='.75'><stop offset='0' stop-color='#fff' stop-opacity='.5'/><stop offset='1' stop-color='#fff' stop-opacity='0'/></radialGradient><radialGradient id='sk' cx='.4' cy='.35' r='.8'><stop offset='0' stop-color='#fff' stop-opacity='.16'/><stop offset='1' stop-color='#000' stop-opacity='.08'/></radialGradient></defs><rect width='400' height='520' fill='url(#b)'/><rect width='400' height='520' fill='url(#l)'/>${inner}</svg>`;
const eyes = (c) => `<path d='M164 240q12-9 24 0M212 240q12-9 24 0' stroke='${c}' stroke-width='4.5' fill='none' stroke-linecap='round'/>`;
const PEOPLE = {
  ananya: SVG(`
    <path d='M116 210C106 124 158 90 205 90C264 90 304 130 294 214C302 300 322 366 336 440L64 440C84 366 108 300 116 210Z' fill='#24150F'/>
    <path d='M170 296L170 364C184 378 216 378 230 364L230 296Z' fill='#97603F'/>
    <path d='M36 520C44 430 92 392 152 378C172 404 228 404 248 378C308 392 356 430 364 520Z' fill='#C8922E'/>
    <path d='M152 378C172 404 228 404 248 378C232 371 168 371 152 378Z' fill='#97603F'/>
    <ellipse cx='200' cy='230' rx='70' ry='86' fill='#B27652'/><ellipse cx='200' cy='230' rx='70' ry='86' fill='url(#sk)'/>
    <path d='M130 236C120 150 172 118 216 126C256 133 282 164 276 218C262 180 234 160 198 164C174 166 148 192 138 244Z' fill='#24150F'/>
    <path d='M132 214C116 292 122 354 106 420L142 420C148 352 140 292 148 240Z' fill='#24150F'/>
    <path d='M270 196C288 282 282 352 298 424L262 418C258 346 262 284 256 230Z' fill='#24150F'/>
    ${eyes('#3B2216')}
    <path d='M200 250q-5 15 3 17' stroke='#86512F' stroke-width='3.5' fill='none' stroke-linecap='round'/>
    <path d='M184 283q16 13 32 0' stroke='#6E2A28' stroke-width='5' fill='none' stroke-linecap='round'/>
    <circle cx='163' cy='266' r='13' fill='#E0705F' opacity='.3'/><circle cx='237' cy='266' r='13' fill='#E0705F' opacity='.3'/>
    <circle cx='137' cy='300' r='7' fill='#F0C766'/>`, '#F3D6B8', '#D8936F'),
  arjun: SVG(`
    <path d='M170 300L170 372L200 428L230 372L230 300Z' fill='#8E5B3B'/>
    <path d='M34 520C42 432 94 394 152 382L200 428L248 382C306 394 358 432 366 520Z' fill='#3D5D7E'/>
    <path d='M152 382L200 428L176 446L138 394Z M248 382L200 428L224 446L262 394Z' fill='#2F4B67'/>
    <ellipse cx='131' cy='238' rx='12' ry='20' fill='#9C6644'/><ellipse cx='269' cy='238' rx='12' ry='20' fill='#9C6644'/>
    <ellipse cx='200' cy='228' rx='70' ry='84' fill='#A56C4A'/><ellipse cx='200' cy='228' rx='70' ry='84' fill='url(#sk)'/>
    <path d='M130 222C120 146 162 112 208 114C256 116 284 150 272 224C266 194 256 176 236 168C206 178 168 170 148 180C138 192 134 206 130 222Z' fill='#1A110C'/>
    <path d='M132 244C136 302 166 324 200 326C234 324 264 302 268 244C262 272 250 286 236 288C222 278 178 278 164 288C150 286 138 272 132 244Z' fill='#20140E'/>
    <path d='M164 216q14-7 28-2M208 214q14-5 28 2' stroke='#1A110C' stroke-width='6' fill='none' stroke-linecap='round'/>
    ${eyes('#2A1810')}
    <path d='M200 246q-6 16 3 19' stroke='#7A4A2E' stroke-width='3.5' fill='none' stroke-linecap='round'/>
    <path d='M184 296q16 11 32 0' stroke='#F3E6D8' stroke-width='4.5' fill='none' stroke-linecap='round'/>`, '#C3D0B6', '#738F7D'),
  meera: SVG(`
    <path d='M172 300L172 364C186 376 214 376 228 364L228 300Z' fill='#B07850'/>
    <path d='M36 520C44 432 94 394 152 380C174 398 226 398 248 380C306 394 356 432 364 520Z' fill='#F1ECE3'/>
    <ellipse cx='200' cy='230' rx='68' ry='84' fill='#C48A64'/><ellipse cx='200' cy='230' rx='68' ry='84' fill='url(#sk)'/>
    <path d='M122 300C110 200 140 120 204 118C268 118 296 196 280 300L256 300C262 240 258 210 250 196C222 200 176 196 150 186C144 214 142 250 148 300Z' fill='#34211A'/>
    ${eyes('#3B2216')}
    <path d='M200 250q-5 14 3 16' stroke='#93603F' stroke-width='3.5' fill='none' stroke-linecap='round'/>
    <path d='M186 282q14 11 28 0' stroke='#7A3030' stroke-width='5' fill='none' stroke-linecap='round'/>
    <circle cx='164' cy='266' r='12' fill='#E0705F' opacity='.28'/><circle cx='236' cy='266' r='12' fill='#E0705F' opacity='.28'/>`, '#DCD2EE', '#9888C4'),
  kabir: SVG(`
    <path d='M170 300L170 372C186 384 214 384 230 372L230 300Z' fill='#7E4F33'/>
    <path d='M34 520C42 432 94 394 152 382C174 400 226 400 248 382C306 394 358 432 366 520Z' fill='#1F1F1F'/>
    <ellipse cx='200' cy='230' rx='70' ry='84' fill='#8E5A3B'/><ellipse cx='200' cy='230' rx='70' ry='84' fill='url(#sk)'/>
    <g fill='#15100D'><circle cx='150' cy='176' r='30'/><circle cx='186' cy='150' r='34'/><circle cx='226' cy='152' r='32'/><circle cx='258' cy='180' r='28'/><circle cx='136' cy='210' r='20'/><circle cx='266' cy='212' r='20'/></g>
    <g fill='none' stroke='#15100D' stroke-width='5'><rect x='156' y='222' width='38' height='30' rx='10'/><rect x='206' y='222' width='38' height='30' rx='10'/><path d='M194 234h12'/></g>
    <path d='M200 256q-5 13 3 15' stroke='#6E4229' stroke-width='3.5' fill='none' stroke-linecap='round'/>
    <path d='M184 286q16 12 32 0' stroke='#4A2418' stroke-width='5' fill='none' stroke-linecap='round'/>`, '#EEDFAE', '#BE9C57'),
};
const uri = (svg) => `url("data:image/svg+xml;utf8,${encodeURIComponent(svg)}")`;
function paintPhotos(root = document) {
  root.querySelectorAll('.ph[data-who]').forEach((el) => {
    const who = el.dataset.who;
    el.style.backgroundImage = `url("photos/${who}.jpg"), ${uri(PEOPLE[who])}`;
  });
}

