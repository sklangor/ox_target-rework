import { createOptions, updateExpandedSubmenus } from "./createOptions.js";
import { fetchNui } from "./fetchNui.js";

const optionsWrapper = document.getElementById("options-wrapper");
const body = document.body;
const eye = document.getElementById("eyeSvg");

let menuOpen = false;

// Écouter le clic droit pour ouvrir le menu
document.addEventListener("contextmenu", async (e) => {
  e.preventDefault();
  
  if (!body.style.visibility || body.style.visibility === "hidden") return;
  
  // Pendant la sélection (clic), curseur en mode grabbing
  body.style.cursor = "grabbing";

  const cursorX = e.clientX / window.innerWidth;
  const cursorY = e.clientY / window.innerHeight;

  // Demander les options au Lua
  const response = await fetchNui("requestTarget", {
    cursor: { x: cursorX, y: cursorY }
  });

  if (response && response.success && (response.options || response.zones)) {
    menuOpen = true;
    optionsWrapper.innerHTML = "";

    // Positionner les options à côté du curseur
    optionsWrapper.style.left = `${e.clientX + 15}px`;
    optionsWrapper.style.top = `${e.clientY + 15}px`;

    // Quand le menu est ouvert, curseur normal
    body.style.cursor = "default";

    // Update expanded submenus state
    if (response.expandedSubmenus) {
      updateExpandedSubmenus(response.expandedSubmenus);
    }

    if (response.options) {
      for (const type in response.options) {
        response.options[type].forEach((data, id) => {
          createOptions(type, data, id + 1, null, "", response.expandedSubmenus || {}, null);
        });
      }
    }

    if (response.zones) {
      for (let i = 0; i < response.zones.length; i++) {
        response.zones[i].forEach((data, id) => {
          createOptions("zones", data, id + 1, i + 1, "", response.expandedSubmenus || {}, null);
        });
      }
    }
  } else {
    // Si aucune option, revenir en curseur grab
    body.style.cursor = "grab";
  }
});

// Fermer le menu si on clique ailleurs
document.addEventListener("mousedown", (e) => {
  if (menuOpen && e.button !== 2 && !optionsWrapper.contains(e.target)) {
    optionsWrapper.innerHTML = "";
    menuOpen = false;
    fetchNui("closeTarget", {});
    // Repasser en mode grab (pointeur libre)
    body.style.cursor = "grab";
  }
});

window.addEventListener("message", (event) => {
  switch (event.data.event) {
    case "visible": {
      body.style.visibility = event.data.state ? "visible" : "hidden";
      if (!event.data.state) {
        optionsWrapper.innerHTML = "";
        menuOpen = false;
        body.style.cursor = "grab";
      }
      if (eye) {
        eye.classList.remove("eye-hover");
      }
      return;
    }

    case "leftTarget": {
      optionsWrapper.innerHTML = "";
      menuOpen = false;
      body.style.cursor = "grab";
      if (eye) {
        eye.classList.remove("eye-hover");
      }
      return;
    }

    case "closeMenu": {
      // Fermer le menu visuellement mais garder le curseur libre
      optionsWrapper.innerHTML = "";
      menuOpen = false;
      body.style.cursor = "grab";
      fetchNui("closeTarget", {});
      return;
    }
  }
});
