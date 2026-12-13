// Baut demo-teilen.html: zusammengepresste Version von demo.html zum Weitergeben
const fs=require('fs');const {minify}=require('/tmp/minify/node_modules/html-minifier-terser');
(async()=>{
 const src=fs.readFileSync('/home/user/gymtracker/demo.html','utf8');
 let out=await minify(src,{collapseWhitespace:true,removeComments:true,minifyCSS:true,
   minifyJS:{compress:{passes:1},mangle:{toplevel:false},format:{comments:false}},
   removeAttributeQuotes:false,keepClosingSlash:true});
 const note='<!-- © 2026 Lisa Marie Trauernicht · Strive · Alle Rechte vorbehalten. Nutzung, Kopie, Änderung oder Weitergabe nur mit schriftlicher Erlaubnis. -->';
 out=out.replace(/^<!DOCTYPE html>/i,'<!DOCTYPE html>'+note);
 out=out.replace('<head>','<head><meta name="robots" content="noindex">');
 fs.writeFileSync('/home/user/gymtracker/demo-teilen.html',out);
 console.log('share ok',src.length,'->',out.length);
})();
