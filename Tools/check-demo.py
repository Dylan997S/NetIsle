"""Public showcase smoke test. Uses an isolated Playwright browser profile and a fabricated sentinel."""
from pathlib import Path
import os, subprocess, sys, tempfile
from playwright.sync_api import sync_playwright

def tap(page, what, ident='', area=''):
    selector = area+' [data-do="'+what+'"]'+('[data-id="'+ident+'"]' if ident else '')
    page.locator(selector.strip()).first.click()

def expect_cues(page, count):
    for _ in range(32):
        if page.evaluate('cues.length') == count: return
        page.wait_for_timeout(50)
    raise AssertionError(('expected sounds',count,page.evaluate('cues')))


def check(browser, demo, locale, width):
    context = browser.new_context(locale=locale, viewport={'width':width,'height':900},
                                  reduced_motion='reduce', accept_downloads=False)
    p = context.new_page()
    p.set_default_timeout(4200)
    errors, traffic = [], []
    p.on('pageerror', lambda ex: errors.append(str(ex)))
    p.on('console',lambda msg: errors.append(msg.text) if msg.type=='error' else None)
    p.on('request',lambda r:traffic.append(r.url.split(':')[0]) if r.url.startswith('http') else None)
    p.add_init_script("""
      localStorage.setItem('isle.v2.offline', '{"devices":[{"name":"LOCAL SENTINEL"}]}');
      window.readKeys=[]; window.cues=[];
      const get=Storage.prototype.getItem, play=AudioBufferSourceNode.prototype.start;
      Storage.prototype.getItem=function(k){readKeys.push(k); return get.call(this,k)};
      AudioBufferSourceNode.prototype.start=function(...args){
        cues.push(this.buffer.duration); return play.apply(this,args)
      };
    """)
    try:
        p.goto(demo.as_uri())
        p.locator('.hero-count strong').wait_for()
        assert p.locator('.hero-count strong').inner_text()=='17'
        assert 'LOCAL SENTINEL' not in p.inner_text('body')
        assert not p.locator('input[type=file], [data-do=new]').count()
        assert p.evaluate('cues.length')==0
        tap(p,'path',area='.hero-content')
        tap(p,'site','Cabin' if locale.startswith('en') else '山屋')
        expect_cues(p,1)
        assert p.locator('.hero-count strong').inner_text()=='11'
        assert abs(p.evaluate('cues[0]')-.126)<.002
        tap(p, 'settings',area='.side-bottom' if width>=1200 else 'header')
        toggle=p.locator('[data-do=sounds]')
        assert toggle.get_attribute('aria-checked')=='true'
        assert not p.locator('[data-do=import],[data-do=export]').count()
        toggle.click()
        assert toggle.get_attribute('aria-checked')=='false'
        tap(p, 'close', area='.sheet-top')
        tap(p,'demo',area='header')
        assert p.locator('.hero-count strong').inner_text()=='17'
        tap(p,'detail',area='.attention')
        tap(p,'pin',area='.services')
        p.wait_for_timeout(450)
        assert p.evaluate('cues.length')==1
        tap(p, 'close', area='.sheet-top')
        p.reload()
        p.locator('.hero-count strong').wait_for()
        tap(p,'settings',area='.side-bottom' if width>=1200 else 'header')
        assert toggle.get_attribute('aria-checked')=='false'
        toggle.click()
        expect_cues(p,1)
        tap(p,'close',area='.sheet-top')
        tap(p,'detail',area='.attention')
        p.wait_for_timeout(400)
        tap(p,'pin',area='.services')
        expect_cues(p,2)
        assert abs(p.evaluate('cues[1]')-.187)<.002
        tap(p, 'close', area='.sheet-top')
        tap(p,'demo',area='header')
        assert p.evaluate("readKeys.every(x=>x.startsWith('isle.demo.'))")
        assert 'LOCAL SENTINEL' in p.evaluate("localStorage.getItem('isle.v2.offline')")
        assert not traffic and not errors,(traffic,errors)
        print(locale,width,'isolated sample mode, reset, muted reload and two cue buffers passed')
    finally:
        context.close()

if __name__=='__main__':
    with tempfile.TemporaryDirectory() as temp, sync_playwright() as pw:
        demo=Path(temp)/'NetIsle-Showcase.html'
        subprocess.run([sys.executable, Path(__file__).parent/'web-preview.py',demo,'system','--showcase'],check=True)
        browser=pw.chromium.launch(executable_path=os.environ.get('ISLE_CHROMIUM'))
        try:
            for language in ('en-US','zh-CN'):
                for width in (1440,390): check(browser,demo,language,width)
        finally:
            browser.close()
