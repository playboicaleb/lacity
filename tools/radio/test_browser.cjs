// Real Chromium integration test, mobile viewport; no requests to GitHub or Roblox.
const assert=require('node:assert/strict');
const {chromium}=require('playwright-core');
(async()=>{
 const browser=await chromium.launch({executablePath:process.env.CHROME_BIN||'/usr/bin/google-chrome',headless:true,args:['--no-sandbox']});
 try {
  const page=await browser.newPage({viewport:{width:393,height:852},isMobile:true,hasTouch:true});
  const errors=[];page.on('pageerror',e=>errors.push(e.message));
  let payload;
  // UI regression tests use an isolated fixture, never the evolving production catalog.
  await page.route('**/catalog.json',route=>route.fulfill({json:{volume:.42,stations:[{name:'RASPA FM',songs:[{track:'Test artist',artist:'Young Caleb',audio:'rbxassetid://99',duration:20}]},{name:'HOUSE FM',songs:[]}]}}));
  await page.route('https://github.com/**',async route=>{
   payload=JSON.parse(new URL(route.request().url()).searchParams.get('body'));
   await route.fulfill({status:200,body:'GitHub request intercepted for test'});
  });
  const open=async()=>{await page.goto('http://127.0.0.1:8765/');await page.locator('#stationCards .station-card').first().waitFor()};
  await open();
  await Promise.all([page.waitForURL('https://github.com/**'),page.locator('#artistToggle').click()]);
  assert.deepEqual(payload,{action:'artist_visibility',artist:'Young Caleb',hidden:true});
  await open();
  // Existing production-style uppercase station must be usable without createStation.
  await page.locator('.station-card').filter({hasText:'HOUSE FM'}).getByRole('button',{name:'+ Añadir canción',exact:true}).click();
  assert.equal(await page.locator('#station').inputValue(),'HOUSE FM');
  await page.locator('#asset').fill('1234567892');await page.locator('#track').fill('Existing station song');
  await Promise.all([page.waitForURL('https://github.com/**'),page.locator('#submit').click()]);
  assert.equal(payload.station,'HOUSE FM');assert.equal(payload.createStation,undefined);
  await open();
  await page.locator('#stationName').fill('Test House Draft FM');
  await page.locator('#addStation').click();
  await page.reload();
  const card=page.locator('.station-card').filter({hasText:'Test House Draft FM'});
  await card.getByRole('button',{name:'+ Añadir canción',exact:true}).click();
  assert.equal(await page.locator('#station').inputValue(),'Test House Draft FM');
  assert.equal(await page.locator('#submit').innerText(),'Publicar emisora + canción');
  await page.locator('#asset').fill('1234567890');
  await page.locator('#track').fill('Test song');
  await page.locator('#start').fill('15');
  await page.locator('#gain').fill('2.2');
  await Promise.all([page.waitForURL('https://github.com/**'),page.locator('#submit').click()]);
  assert.equal(payload.station,'Test House Draft FM');assert.equal(payload.createStation,true);
  assert.equal(payload.song.audio,'rbxassetid://1234567890');assert.equal(payload.song.startAt,15);assert.equal(payload.song.gain,2.2);
  await open();
  await page.locator('#new').click();
  await page.locator('#station').selectOption('__new_station__');
  await page.locator('#newStationName').fill('Fresh FM');
  await page.locator('#asset').fill('1234567891');await page.locator('#track').fill('Other song');
  await Promise.all([page.waitForURL('https://github.com/**'),page.locator('#submit').click()]);
  assert.equal(payload.station,'Fresh FM');assert.equal(payload.createStation,true);
  await open();
  await page.locator('.station-card').filter({hasText:'Test House Draft FM'}).getByRole('button',{name:'+ Añadir canción',exact:true}).click();
  await page.locator('#sourceMode').selectOption('file');
  const wav=Buffer.alloc(16044);wav.write('RIFF',0);wav.writeUInt32LE(16036,4);wav.write('WAVEfmt ',8);wav.writeUInt32LE(16,16);wav.writeUInt16LE(1,20);wav.writeUInt16LE(1,22);wav.writeUInt32LE(8000,24);wav.writeUInt32LE(16000,28);wav.writeUInt16LE(2,32);wav.writeUInt16LE(16,34);wav.write('data',36);wav.writeUInt32LE(16000,40);
  await page.locator('#file').setInputFiles({name:'test.wav',mimeType:'audio/wav',buffer:wav});
  await page.locator('#rights').check();await page.locator('#track').fill('Test upload');
  await page.locator('#fileFields summary').click();
  await page.locator('#manualPath').click();
  assert.match(await page.locator('#privatePath').inputValue(),/^radio\/[a-f0-9-]{36}\.wav$/);
  await Promise.all([page.waitForURL('https://github.com/**'),page.locator('#submit').click()]);
  assert.equal(payload.station,'Test House Draft FM');assert.equal(payload.createStation,true);assert.equal(payload.song.audio,'');assert.equal(payload.rights,true);assert.match(payload.source,/^radio\//);
  await open();
  await page.locator('#stationName').fill('Empty FM');
  await Promise.all([page.waitForURL('https://github.com/**'),page.locator('#publishEmpty').click()]);
  assert.deepEqual(payload,{action:'station',name:'Empty FM'});
  assert.deepEqual(errors,[]);
  console.log('PASS: mobile browser, draft after reload + song, create from editor, empty station');
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
