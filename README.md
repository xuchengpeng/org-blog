# org-blog

Publish org blog:

```emacs-lisp
emacs -Q --script publish.el
```

Minify CSS/JavaScript/HTML and run Pagefind to index the site after publishing:

```bash
npm run build
```

Add org capture template:

```emacs-lisp
(with-eval-after-load 'org-capture
  (defun +org-capture-org-blog ()
    (let* ((dir (completing-read "Select subdirectory: " '("posts")))
           (title (read-from-minibuffer "New file TITLE: "))
           (filename (downcase (string-trim (replace-regexp-in-string "[^A-Za-z0-9]+" "-" title) "-" "-"))))
      (expand-file-name
       (format "org/%s/%s-%s.org" dir (format-time-string "%Y-%m-%d") filename)
       "/path/to/org-blog/")))
  (add-to-list 'org-capture-templates
               '("o" "Org Blog" plain
                 (file +org-capture-org-blog)
                 "#+TITLE: \n#+AUTHOR: \n#+DESCRIPTION: \n#+FILETAGS: \n#+DATE: %T\n#+LANGUAGE: zh\n" :jump-to-captured t)
               t))
```
