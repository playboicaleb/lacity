// Real Chromium integration test, mobile viewport; no requests to GitHub or Roblox.
const assert=require('node:assert/strict');
const {chromium}=require('playwright-core');
(async()=>{
 const browser=await chromium.launch({executablePath:process.env.CHROME_BIN||'/usr/bin/google-chrome',headless:true,args:['--no-sandbox']});
 try {
  const page=await browser.newPage({viewport:{width:393,height:852},isMobile:true,hasTouch:true});
  const errors=[];page.on('pageerror',e=>errors.push(e.message));
  let payload;
  await page.route('https://github.com/**',async route=>{
   payload=JSON.parse(new URL(route.request().url()).searchParams.get('body'));
   await route.fulfill({status:200,body:'GitHub request intercepted for test'});
  });
  const open=async()=>{await page.goto('http://127.0.0.1:8765/');await page.locator('#stationCards .station-card').first().waitFor()};
  await open();
  await page.locator('#stationName').fill('House FM');
  await page.locator('#addStation').click();
  await page.reload();
  const card=page.locator('.station-card').filter({hasText:'House FM'});
  await card.getByRole('button',{name:'+ Añadir canción',exact:true}).click();
  assert.equal(await page.locator('#station').inputValue(),'House FM');
  assert.equal(await page.locator('#submit').innerText(),'Publicar emisora + canción');
  await page.locator('#asset').fill('1234567890');
  await page.locator('#track').fill('Test song');
  await page.locator('#start').fill('15');
  await page.locator('#gain').fill('2.2');
  await Promise.all([page.waitForURL('https://github.com/**'),page.locator('#submit').click()]);
  assert.equal(payload.station,'House FM');assert.equal(payload.createStation,true);
  assert.equal(payload.song.audio,'rbxassetid://1234567890');assert.equal(payload.song.startAt,15);assert.equal(payload.song.gain,2.2);
  await open();
  await page.locator('#new').click();
  await page.locator('#station').selectOption('__new_station__');
  await page.locator('#newStationName').fill('Fresh FM');
  await page.locator('#asset').fill('1234567891');await page.locator('#track').fill('Other song');
  await Promise.all([page.waitForURL('https://github.com/**'),page.locator('#submit').click()]);
  assert.equal(payload.station,'Fresh FM');assert.equal(payload.createStation,true);
  await open();
  await page.locator('#stationName').fill('Empty FM');
  await Promise.all([page.waitForURL('https://github.com/**'),page.locator('#publishEmpty').click()]);
  assert.deepEqual(payload,{action:'station',name:'Empty FM'});
  assert.deepEqual(errors,[]);
  console.log('PASS: mobile browser, draft after reload + song, create from editor, empty station');
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
