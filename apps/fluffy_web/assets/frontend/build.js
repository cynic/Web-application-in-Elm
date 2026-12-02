const esbuild = require('esbuild');
const ElmPlugin = require('esbuild-plugin-elm');

const isProduction = process.env.MIX_ENV === "prod"

async function watch() {
  const ctx = await esbuild.context({
    entryPoints: ['csvupload.js', 'contact.js', 'home.js', 'publish_data.js', 'surveys.js', 'combined_surveys.js', 'uploading_data.js', 'survey_forms.js', 'sign_up.js', 'records.js', 'continents.js', 'upload_page.js', 'help.js', 'countries.js', 'implementers.js', 'survey_details.js', 'sites.js', 'locations.js'],
    bundle: true,
    outdir: '../../priv/static/js',
    format: 'esm',
    plugins: [
      ElmPlugin({
        debug: true
      }),
    ],
  }).catch(_e => process.exit(1))
  await ctx.watch()
}

async function build() {
  await esbuild.build({
    entryPoints: ['csvupload.js', 'contact.js', 'home.js', 'publish_data.js', 'surveys.js', 'combined_surveys.js', 'uploading_data.js', 'survey_forms.js', 'sign_up.js', 'records.js', 'continents.js', 'upload_page.js', 'help.js', 'countries.js', 'implementers.js', 'survey_details.js', 'sites.js', 'locations.js'],
    bundle: true,
    minify: true,
    outdir: '../js',
    format: 'esm',
    plugins: [
      ElmPlugin(),
    ],
  }).catch(_e => process.exit(1))
}

if (isProduction)
  build()
else
  watch()