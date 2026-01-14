# ox_target

![](https://img.shields.io/github/downloads/overextended/ox_target/total?logo=github)
![](https://img.shields.io/github/downloads/overextended/ox_target/latest/total?logo=github)
![](https://img.shields.io/github/contributors/overextended/ox_target?logo=github)
![](https://img.shields.io/github/v/release/overextended/ox_target?logo=github) 


A performant and flexible standalone "third-eye" targeting resource, with additional functionality for supported frameworks.

ox_target is the successor to qtarget, which was a mostly-compatible fork of bt-target.
To improve many design flaws, ox_target has been written from scratch and drops support for bt-target/qtarget standards, though partial compatibility is being implemented where possible.


## 📚 Documentation

https://overextended.dev/ox_target

## 💾 Download

https://github.com/overextended/ox_target/releases/latest/download/ox_target.zip

## ✨ Features

- Improved entity and world collision than its predecessor.
- Improved error handling when running external code.
- Menus for nested target options.
- Partial compatibility for qtarget (the thing qb-target is based on, I made the original idiots).
- Registering options no longer overrides existing options.
- Groups and items checking for supported frameworks.


Parfait, voici **un README court**, clair, **uniquement pour expliquer comment créer un submenu avec ox_target**, sans entrer dans le reste.

---

## 📂 ox_target – Submenu Usage

ox_target allows you to create **nested interaction menus (submenus)** by defining a **parent option** that contains a `submenu` table. This is useful to group related actions under a single category and keep the target menu clean.

### 🔹 Basic Submenu Structure

A submenu is created by adding the `submenu` property to a target option.

```lua
exports.ox_target:addGlobalPlayer({
    {
        name = 'player_actions',
        icon = 'fa-solid fa-users',
        label = 'Actions',
        canInteract = function(entity)
            return true
        end,
        submenu = {
            {
                name = 'example_action',
                icon = 'fa-solid fa-bolt',
                label = 'Example action',
                canInteract = function(entity)
                    return true
                end,
                onSelect = function(data)
                    print('Action selected')
                end
            }
        }
    }
})
```

### 🔹 How It Works

* The **parent option** (`player_actions`) acts as a category.
* Clicking it opens a **new menu** containing the options defined in `submenu`.
* Each submenu option behaves like a normal ox_target option (`canInteract`, `onSelect`, icons, labels).
* If the parent `canInteract` returns false, the submenu will not be accessible.

### 🔹 Use Cases

* Player actions (carry, escort, search)
* Vehicle interactions (lock, inspect, repair)
* Job-specific menus
* Context-based roleplay interactions

This system improves **readability, UX, and performance** by avoiding long flat target lists and organizing interactions logically.