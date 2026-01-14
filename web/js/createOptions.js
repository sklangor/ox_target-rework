import { fetchNui } from "./fetchNui.js";

const optionsWrapper = document.getElementById("options-wrapper");
let expandedSubmenus = {};

// Ouvre/ferme un sous-menu (parent uniquement)
function toggleSubmenu(optionElement, optionPath) {
  const submenuContainer = optionElement.nextElementSibling;
  if (!submenuContainer || !submenuContainer.classList.contains("submenu-container")) return;

  const isCurrentlyExpanded = expandedSubmenus[optionPath] === true;

  if (isCurrentlyExpanded) {
    // Collapse
    submenuContainer.style.display = "none";
    optionElement.classList.remove("submenu-expanded");
    expandedSubmenus[optionPath] = false;
  } else {
    // Expand
    submenuContainer.style.display = "block";
    optionElement.classList.add("submenu-expanded");
    expandedSubmenus[optionPath] = true;
  }
}

// Exécute une option (feuille ou parent si besoin) via NUI
function onClick() {
  // when nuifocus is disabled after a click, the hover event is never released
  this.style.pointerEvents = "none";

  const submenuPath = this.dataset.submenuPath || null;

  // Envoi au Lua: si submenuPath existe on cible une option de sous-menu
  const selectData = [this.targetType, this.targetId, this.zoneId];
  if (submenuPath) {
    selectData.push(submenuPath);
  }

  fetchNui("select", selectData);

  // is there a better way to handle this? probably
  setTimeout(() => (this.style.pointerEvents = "auto"), 100);
}

export function createOptions(type, data, id, zoneId, parentPath = "", expandedState = {}, parentContainer = null, submenuPath = null) {
  if (data.hide) return;

  const container = parentContainer || optionsWrapper;
  const optionPath = parentPath || `${type || 'zone'}_${id}_${zoneId || ''}`;
  const hasSubmenu = data.submenu && Array.isArray(data.submenu) && data.submenu.length > 0;
  const isExpanded = expandedState[optionPath] === true;

  const option = document.createElement("div");
  const iconElement = `<i class="fa-fw ${data.icon} option-icon" ${
    data.iconColor ? `style = color:${data.iconColor} !important` : null
  }"></i>`;

  let submenuIndicator = "";
  if (hasSubmenu) {
    submenuIndicator = `<i class="fa-fw fa-solid fa-chevron-right submenu-indicator"></i>`;
  }

  option.innerHTML = `${iconElement}<p class="option-label">${data.label}</p>${submenuIndicator}`;
  option.className = "option-container";
  if (hasSubmenu && isExpanded) {
    option.classList.add("submenu-expanded");
  }
  if (parentContainer) {
    option.classList.add("submenu-item");
  }
  option.targetType = type;
  option.targetId = id;
  option.zoneId = zoneId;
  option.dataset.hasSubmenu = hasSubmenu ? "true" : "false";
  option.dataset.optionPath = optionPath;
  if (submenuPath) {
    option.dataset.submenuPath = submenuPath;
  }

  // Clic gauche : ouvrir/fermer le sous-menu (si parent) OU exécuter l'action
  // Clic droit : ignoré (on ne s'en sert plus pour exécuter)
  option.addEventListener("mousedown", (e) => {
    // Left click
    if (e.button === 0) {
      // N'importe quelle option qui a un submenu (même dans un submenu) agit comme parent
      const isParentWithSubmenu = hasSubmenu;

      // Si c'est un parent avec sous-menu -> ouvrir/fermer le sous-menu
      if (isParentWithSubmenu) {
        e.preventDefault();
        toggleSubmenu(option, optionPath);
        return;
      }

      // Sinon (feuille ou élément de sous-menu) -> exécuter l'action
      e.preventDefault();
      onClick.call(option);
      return;
    }

    // On ignore les autres boutons (clic droit, etc.)
  });
  container.appendChild(option);

  // Create submenu container if submenu exists
  if (hasSubmenu) {
    const submenuContainer = document.createElement("div");
    submenuContainer.className = "submenu-container";
    submenuContainer.style.display = isExpanded ? "block" : "none";
    
    data.submenu.forEach((submenuItem, submenuId) => {
      const submenuItemPath = `${optionPath}_sub_${submenuId}`;
      // Build submenu path: if parent has submenuPath, append to it, otherwise start new
      const submenuIndexPath = submenuPath ? `${submenuPath}_${submenuId}` : `${submenuId}`;
      createOptions(type, submenuItem, id, zoneId, submenuItemPath, expandedState, submenuContainer, submenuIndexPath);
    });
    
    container.appendChild(submenuContainer);
  }
}

// Export function to update expanded submenus state
export function updateExpandedSubmenus(state) {
  expandedSubmenus = state || {};
}
