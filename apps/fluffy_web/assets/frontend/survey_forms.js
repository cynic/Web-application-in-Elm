import { Elm } from './src/SurveyForms.elm';

export function start_elm(flags) {
  return Elm.SurveyForms.init({
    node: document.getElementById("myapp"),
    flags: flags
  });
}
