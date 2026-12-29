from pathlib import Path
from playwright.sync_api import sync_playwright
import os
root=Path(__file__).resolve().parents[1]
out=Path(os.environ['LOCALAPPDATA'])/'BF1Emperor'/'OfflineModCheck-20261217'
with sync_playwright() as pw:
    browser=pw.chromium.launch(channel='msedge',headless=True)
    p=browser.new_page(offline=True,viewport={'width':1100,'height':840},device_scale_factor=0.74)
    errors=[]
    p.on('pageerror',lambda err: errors.append(str(err)))
    p.goto((root/'西奈沙漠.html').as_uri())
    assert p.locator('article').count()==11
    assert p.locator('#births circle').count()==128 and p.locator('.pickup').count()==96
    for i in range(1,9):
        p.locator('#gun').select_option(index=i)
        assert p.locator('.pickup:not(.dim)').count()==12
    p.locator('#gun').select_option(index=0)
    p.locator('#starts').click()
    assert not p.locator('#births').is_visible()
    p.locator('#starts').click()
    assert p.locator('#births').is_visible()
    p.screenshot(path=str(out/'sinai-page.png'),full_page=True)
    for w in (1100,375,320):
        p.set_viewport_size({'width':w,'height':760})
        p.locator('#zoom').click()
        assert p.locator('#field').get_attribute('viewBox')=='-112 -107 388 336'
        assert p.evaluate('document.documentElement.scrollWidth<=innerWidth')
        p.locator('#zoom').click()
        assert p.locator('#field').get_attribute('viewBox')=='-775 -835 1280 1110'
        for i,t in enumerate([0,20,36,52,68,86,117]):
            p.locator('#steps button').nth(i).click()
            assert p.locator('#time').input_value()==str(t)
            assert p.evaluate('document.documentElement.scrollWidth<=innerWidth')
            assert p.locator('#signals .edge').count()==[0,24,24,16,12,8,0][i]
            assert p.locator('#signals path').count()==int(i<6)
            assert bool(p.locator('#target').get_attribute('points'))==(i<5)
        p.locator('#play').click()
        p.wait_for_function("Number(document.getElementById('time').value)>0 && Number(document.getElementById('time').value)<50")
        p.locator('#play').click()
        print(w,'PASS')
    assert not errors,errors
    browser.close()