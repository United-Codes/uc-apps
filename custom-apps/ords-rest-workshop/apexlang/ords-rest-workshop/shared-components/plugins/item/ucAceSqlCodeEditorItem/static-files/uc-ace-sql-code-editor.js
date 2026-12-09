(function (apex, $) {
  "use strict";

  function escapeHtml(value) {
    return String(value).replace(/[&<>"']/g, function (ch) {
      return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[ch];
    });
  }

  function init(config) {
    var item = apex.item(config.itemName),
      field = document.getElementById(config.itemName),
      host = document.getElementById(config.hostId),
      result = document.getElementById(config.resultId),
      button = document.getElementById(config.buttonId),
      dismiss = document.getElementById(config.dismissId),
      editor;

    if (!field || !host || !window.ace) {
      apex.debug.error("UC ACE SQL Code Editor Item: required markup or Ace runtime is missing", config.itemName);
      return;
    }

    var fieldContainer = host.closest(".t-Form-fieldContainer");
    if (fieldContainer) {
      fieldContainer.classList.add("uc-ace-field-container");
    }

    ace.config.set("basePath", config.pluginPrefix);
    editor = ace.edit(host);
    editor.setTheme(config.theme);
    editor.session.setMode(config.mode);
    editor.setFontSize(config.fontSize);
    editor.setValue(item.getValue() || "", -1);

    editor.session.on("change", function () {
      item.setValue(editor.getValue(), null, true);
      field.value = editor.getValue();
    });

    function clearMarker() {
      if (editor.validationMarkerId != null) {
        editor.session.removeMarker(editor.validationMarkerId);
        editor.validationMarkerId = null;
      }
      if (editor.validationGutterRow != null) {
        editor.session.removeGutterDecoration(editor.validationGutterRow, "ace_validation_error_gutter");
        editor.validationGutterRow = null;
      }
    }

    function showResult(kind, message) {
      result.innerHTML = '<div class="uc-ace-result-' + kind + '">' + escapeHtml(message) + '</div>';
      result.hidden = false;
      if (dismiss) dismiss.hidden = false;
    }

    if (button) {
      button.addEventListener("click", function () {
        var code = editor.getValue();
        clearMarker();
        if (!code.trim()) {
          showResult("success", "Nothing to Validate");
          return;
        }
        showResult("pending", "Validating…");
        apex.server.plugin(config.ajaxIdentifier, { x01: "VALIDATE", f01: code.match(/[\s\S]{1,8000}/g) || [""] }, {
          dataType: "json",
          success: function (data) {
            if (data.status === "SUCCESS") {
              showResult("success", data.message || "Validation Succeeded.");
            } else {
              showResult("fail", data.message || "Validation failed.");
              var line = Number(data.line_number), column = Number(data.column_number);
              if (Number.isInteger(line) && line > 0) {
                var row = line - 1, Range = ace.require("ace/range").Range;
                editor.validationMarkerId = editor.session.addMarker(new Range(row, 0, row, 1), "ace_validation_error_line", "fullLine");
                editor.session.addGutterDecoration(row, "ace_validation_error_gutter");
                editor.validationGutterRow = row;
                // Oracle error columns are one-based; Ace gotoLine columns are zero-based.
                editor.gotoLine(line, Math.max(0, (column || 1) - 1), true);
                editor.focus();
              }
            }
          },
          error: function (xhr, status, error) {
            showResult("fail", "Validation request failed: " + (error || status));
          }
        });
      });
    }
    if (dismiss) {
      dismiss.addEventListener("click", function () {
        result.hidden = true;
        dismiss.hidden = true;
      });
    }

    editor.selection.on("changeCursor", function () {
      var cursor = editor.selection.getCursor();
    document.getElementById(config.statusId).textContent = "Ln " + (cursor.row + 1) + ", Col " + (cursor.column + 1);
    });
    document.getElementById(config.statusId).textContent = "Ln 1, Col 1";
    editor.resize();
    $(window).on("apexwindowresized", function () { editor.resize(); });
    $("#" + config.itemName).data("ucAceEditor", editor);
  }

  window.ucAceSqlCodeEditorItem = { init: init };
})(apex, apex.jQuery);
