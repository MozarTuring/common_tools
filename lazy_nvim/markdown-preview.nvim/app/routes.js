const fs = require('fs')
const path = require('path')
const logger = require('./lib/util/logger')('app/routes')

const routes = []

const use = function (route) {
  routes.unshift((req, res, next) => () => route(req, res, next))
}

// cmd+shift+click in the preview: jump to the clicked source line in Neovim
const jumpScript = `<script>
(function () {
  function hit(e) { return e.metaKey && e.shiftKey }
  document.addEventListener('mousedown', function (e) { if (hit(e)) e.preventDefault() }, true)
  document.addEventListener('click', function (e) {
    if (!hit(e)) return
    var el = e.target.closest('[data-source-line]')
    if (!el) return
    e.preventDefault()
    e.stopPropagation()
    var buf = location.pathname.split('/').pop()
    var line = Number(el.getAttribute('data-source-line')) + 1
    fetch('/_pkq_jump?buf=' + buf + '&line=' + line)
  }, true)
})()
</script>`

// /page/:number
use((req, res, next) => {
  if (/\/page\/\d+/.test(req.asPath)) {
    const html = fs.readFileSync('./out/index.html', 'utf8')
    res.setHeader('content-type', 'text/html; charset=utf-8')
    return res.end(html.replace('</body>', jumpScript + '</body>'))
  }
  next()
})

// /_pkq_jump?buf=N&line=L
use(async (req, res, next) => {
  if (req.asPath === '/_pkq_jump') {
    const q = new URLSearchParams(req.url.replace(/^[^?]*\??/, ''))
    const buf = parseInt(q.get('buf'), 10)
    const line = parseInt(q.get('line'), 10)
    if (buf > 0 && line > 0) {
      try {
        await req.plugin.nvim.command(`lua PkqMkdpJump(${buf}, ${line})`)
      } catch (e) {
        logger.error('jump fail: ', buf, line, e)
      }
    }
    return res.end('ok')
  }
  next()
})

// /_next/path
use((req, res, next) => {
  if (/\/_next/.test(req.asPath)) {
    return fs.createReadStream(path.join('./out', req.asPath)).pipe(res)
  }
  next()
})

// /_static/markdown.css
// /_static/highlight.css
use((req, res, next) => {
  try {
    if (req.mkcss && req.asPath === '/_static/markdown.css') {
      if (fs.existsSync(req.mkcss)) {
        return fs.createReadStream(req.mkcss).pipe(res)
      }
    } else if (req.hicss && req.asPath === '/_static/highlight.css') {
      if (fs.existsSync(req.hicss)) {
        return fs.createReadStream(req.hicss).pipe(res)
      }
    }
  } catch (e) {
    logger.error('load diy css fail: ', req.asPath, req.mkcss, req.hicss)
  }
  next()
})

// /_static/path
use((req, res, next) => {
  if (/\/_static/.test(req.asPath)) {
    const fpath = path.join('./', req.asPath)
    if (fs.existsSync(fpath)) {
      return fs.createReadStream(fpath).pipe(res)
    } else {
      logger.error('No such file:', req.asPath, req.mkcss, req.hicss)
    }
  }
  next()
})

// images
use(async (req, res, next) => {
  logger.info('image route: ', req.asPath)
  const reg = /^\/_local_image_/
  if (reg.test(req.asPath) && req.asPath !== '') {
    const plugin = req.plugin
    const buffers = await plugin.nvim.buffers
    const buffer = buffers.find(b => b.id === Number(req.bufnr))
    if (buffer) {
      let fileDir = ''
      if (req.custImgPath !== '' ){
        fileDir = req.custImgPath
      } else {
        fileDir = await plugin.nvim.call('expand', `#${req.bufnr}:p:h`)
      }

      logger.info('fileDir', fileDir)

      const  mingw_home=process.env.MINGW_HOME;
      if (mingw_home){
        if(! fileDir.includes(':')){
          const cygpath = 'cygpath.exe'
          const cmd=cygpath+' -w'+' -a '+fileDir ;
          logger.info('cmd',cmd)
       
          const { execSync } = require('node:child_process');
          const result = execSync(cmd);
          fileDir=result.toString('utf8').replace('\n','');

          logger.info('New fileDir',fileDir);
        }  
      }

      let imgPath = decodeURIComponent(decodeURIComponent(req.asPath.replace(reg, '')))
      imgPath = imgPath.replace(/\\ /g, ' ')
      if (imgPath[0] !== '/' && imgPath[0] !== '\\') {
        imgPath = path.join(fileDir, imgPath)
      } else if (!fs.existsSync(imgPath)) {
        let tmpDirPath = fileDir
        while (tmpDirPath !== '/' && tmpDirPath !== '\\') {
          tmpDirPath = path.normalize(path.join(tmpDirPath, '..'))
          let tmpImgPath = path.join(tmpDirPath, imgPath)
          if (fs.existsSync(tmpImgPath)) {
            imgPath = tmpImgPath
            break
          }
        }
      }
      logger.info('imgPath', imgPath);
      
      if (fs.existsSync(imgPath) && !fs.statSync(imgPath).isDirectory()) {
        if (imgPath.endsWith('svg')) {
          res.setHeader('content-type', 'image/svg+xml')
        }
        return fs.createReadStream(imgPath).pipe(res)
      }
      logger.error('image not exists: ', imgPath)
    }
  }
  next()
})

// cross-file .md links: open in Neovim and redirect browser
use(async (req, res, next) => {
  if (/\.md$/i.test(req.asPath)) {
    const plugin = req.plugin
    const fileDir = await plugin.nvim.call('expand', `#${req.bufnr}:p:h`)
    const mdPath = path.resolve(fileDir, decodeURIComponent(req.asPath.slice(1)))
    if (fs.existsSync(mdPath)) {
      await plugin.nvim.command('edit ' + mdPath.replace(/ /g, '\\ '))
      const newBuf = await plugin.nvim.call('bufnr', '%')
      res.writeHead(302, { Location: `/page/${newBuf}` })
      res.end()
      return
    }
  }
  next()
})

// 404
use((req, res) => {
  res.statusCode = 404
  return fs.createReadStream(path.join('./out', '404.html')).pipe(res)
})

module.exports = function (req, res, next) {
  return routes.reduce((next, route) => route(req, res, next), next)()
}
