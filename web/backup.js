// Saving a backup file to the phone and reading one back in.
//
//   wattlyBackupSave(name, text) -> 'shared' | 'downloaded' | 'cancelled'
//   wattlyBackupPick()           -> the chosen file's text, or null if cancelled
(function () {
  function toast(name, text, type) {
    return new File([text], name, { type: type });
  }

  // On iPhone this opens the share sheet, where "Save to Files" keeps the file
  // on the phone. Elsewhere (or if sharing isn't possible) it is a download.
  window.wattlyBackupSave = function (name, text) {
    var candidates = [toast(name, text, 'application/json'), toast(name, text, 'text/plain')];
    var shareable = null;
    if (navigator.canShare && navigator.share) {
      for (var i = 0; i < candidates.length && !shareable; i++) {
        try {
          if (navigator.canShare({ files: [candidates[i]] })) shareable = candidates[i];
        } catch (e) { /* try the next type */ }
      }
    }
    function download() {
      var url = URL.createObjectURL(candidates[0]);
      var a = document.createElement('a');
      a.href = url;
      a.download = name;
      a.style.display = 'none';
      document.body.appendChild(a);
      a.click();
      a.remove();
      setTimeout(function () { URL.revokeObjectURL(url); }, 10000);
      return 'downloaded';
    }
    if (!shareable) return Promise.resolve(download());
    return navigator.share({ files: [shareable], title: 'Wattly backup' }).then(
      function () { return 'shared'; },
      function (err) { return err && err.name === 'AbortError' ? 'cancelled' : download(); }
    );
  };

  window.wattlyBackupPick = function () {
    return new Promise(function (resolve) {
      var input = document.createElement('input');
      input.type = 'file';
      input.accept = '.json,application/json,text/plain';
      input.style.display = 'none';
      input.addEventListener('change', function () {
        var file = input.files && input.files[0];
        input.remove();
        if (!file) { resolve(null); return; }
        file.text().then(resolve, function () { resolve(null); });
      });
      input.addEventListener('cancel', function () { input.remove(); resolve(null); });
      document.body.appendChild(input);
      input.click();
    });
  };
})();
