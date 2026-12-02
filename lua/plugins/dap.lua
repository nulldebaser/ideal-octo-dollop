local project = require("nulldebaser.project")

return {
    "mfussenegger/nvim-dap",
    dependencies = {
        {
            "rcarriga/nvim-dap-ui",
            dependencies = { "nvim-neotest/nvim-nio" },
        },
        "mfussenegger/nvim-dap-python",
        "theHamsta/nvim-dap-virtual-text",
        "jay-babu/mason-nvim-dap.nvim",
        "williamboman/mason.nvim",
    },
    config = function()
        local dap = require("dap")
        local dapui = require("dapui")
        local map = function(lhs, rhs, desc)
            vim.keymap.set("n", lhs, rhs, { desc = desc })
        end

        require("mason-nvim-dap").setup({
            ensure_installed = { "codelldb" },
            automatic_installation = true,
        })

        dap.adapters.codelldb = {
            type = "server",
            port = "${port}",
            executable = {
                command = vim.fn.stdpath("data") .. "/mason/bin/codelldb",
                args = { "--port", "${port}" },
            },
        }

        local launch = {
            name = "Launch",
            type = "codelldb",
            request = "launch",
            program = function()
                return project.debug_program(project.root())
            end,
            cwd = function()
                return project.root()
            end,
            stopOnEntry = false,
            runInTerminal = true,
        }
        dap.configurations.c = { launch }
        dap.configurations.cpp = dap.configurations.c

        dapui.setup()
        -- Show variable values inline next to the code while stepping.
        require("nvim-dap-virtual-text").setup({ virt_text_pos = "eol" })
        dap.listeners.after.event_initialized["dapui"] = function()
            dapui.open()
        end
        dap.listeners.before.event_terminated["dapui"] = function()
            dapui.close()
        end
        dap.listeners.before.event_exited["dapui"] = function()
            dapui.close()
        end

        require("dap-python").setup(
            vim.fn.stdpath("data") .. "/debugpy/bin/python"
        )
        map("<leader>Dt", function()
            require("dap-python").test_method()
        end, "DAP: debug Python test under cursor")

        -- JavaScript / TypeScript via vscode-js-debug (Mason: js-debug-adapter).
        -- Node 22.18+ runs .ts files directly, so one config covers both.
        dap.adapters["pwa-node"] = {
            type = "server",
            host = "localhost",
            port = "${port}",
            executable = {
                command = vim.fn.stdpath("data") .. "/mason/bin/js-debug-adapter",
                args = { "${port}" },
            },
        }
        for _, ft in ipairs({ "javascript", "typescript" }) do
            dap.configurations[ft] = {
                {
                    type = "pwa-node",
                    request = "launch",
                    name = "Launch current file (node)",
                    program = "${file}",
                    cwd = "${workspaceFolder}",
                    console = "integratedTerminal",
                },
                {
                    type = "pwa-node",
                    request = "attach",
                    name = "Attach to node --inspect process",
                    processId = require("dap.utils").pick_process,
                    cwd = "${workspaceFolder}",
                },
            }
        end
        map("<leader>Dc", dap.continue, "DAP: continue")
        map("<F5>", function()
            -- Mid-session F5 just continues; otherwise rebuild CMake projects first.
            local root = project.root()
            if dap.session() then
                return dap.continue()
            end
            if vim.bo.filetype == "rust" then
                return vim.cmd.RustLsp("debuggables") -- cargo build + pick target
            end
            if vim.fn.filereadable(root .. "/CMakeLists.txt") == 0 then
                return dap.continue()
            end
            project.cmake_build(root, dap.continue)
        end, "DAP: (CMake build +) continue")
        map("<F10>", dap.step_over, "DAP: step over")
        map("<F11>", dap.step_into, "DAP: step into")
        map("<F12>", dap.step_out, "DAP: step out")
        map("<leader>b", dap.toggle_breakpoint, "DAP: toggle breakpoint")
        map("<leader>B", function()
            dap.set_breakpoint(vim.fn.input("Condition: "))
        end, "DAP: conditional breakpoint")
        map("<leader>Dr", dap.restart, "DAP: restart")
        map("<leader>Dq", dap.terminate, "DAP: quit")
    end,
}
