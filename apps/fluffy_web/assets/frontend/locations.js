import { Elm } from './src/Places.elm';

export function start_elm(flags) {
  return Elm.Places.init({
    node: document.getElementById("myapp"),
    flags: {
      ...flags,
      collection: "Locations"
    }
  });
};
