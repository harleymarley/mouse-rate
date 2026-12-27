# Draws the picture in the download window from bg.html. Run it in this folder (needs playwright and Chrome), then:
#   tiffutil -cathidpicheck background.png background@2x.png -out ../../Resources/dmg/background.tiff
import asyncio, os
from playwright.async_api import async_playwright

async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch(channel='chrome')
        for scale, name in ((1, 'background.png'), (2, 'background@2x.png')):
            page = await b.new_page(viewport={'width': 680, 'height': 510}, device_scale_factor=scale)
            await page.goto('file://' + os.path.abspath('bg.html'))
            await page.wait_for_timeout(500)
            await page.screenshot(path=name)
        await b.close()

asyncio.run(main())
