import fs from 'node:fs'
import path from 'node:path'

const projectRoot = path.resolve(import.meta.dirname, '..')
const distDir = path.resolve(projectRoot, 'dist')

if (path.dirname(distDir) !== projectRoot || path.basename(distDir) !== 'dist') {
  throw new Error(`Refusing to remove unexpected path: ${distDir}`)
}

function removeLink(linkPath) {
  try {
    fs.unlinkSync(linkPath)
  } catch (error) {
    if (error && (error.code === 'EPERM' || error.code === 'EISDIR')) {
      fs.rmdirSync(linkPath)
      return
    }
    throw error
  }
}

function removeRecursive(targetPath) {
  let stat
  try {
    stat = fs.lstatSync(targetPath)
  } catch (error) {
    if (error && error.code === 'ENOENT') return
    throw error
  }

  if (stat.isSymbolicLink()) {
    removeLink(targetPath)
    return
  }

  if (stat.isDirectory()) {
    for (const entry of fs.readdirSync(targetPath)) {
      removeRecursive(path.join(targetPath, entry))
    }
    fs.rmdirSync(targetPath)
    return
  }

  fs.unlinkSync(targetPath)
}

removeRecursive(distDir)
